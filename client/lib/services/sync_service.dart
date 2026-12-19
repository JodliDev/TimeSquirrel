import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'device_name.dart' as device_name;
import '../database/database.dart';
import '../database/syncable_dao.dart';
import '../shared_project/project_share.dart';

final tablesToSync = <String, SyncableDao Function(AppDatabase db)>{
  'projects': (AppDatabase db) {return db.projectDao;},
  'timeblocks': (AppDatabase db) {return db.timeblockDao;},
  'recordings': (AppDatabase db) {return db.recordingDao;},
  'tasks': (AppDatabase db) {return db.taskDao;},
};

const maxUploadEntries = 100;

/// A changed entry, already converted to the json that is sent
typedef _LocalChange = ({String table, Map<String, dynamic> json, Future<void> Function() markUploaded});

/// How often a sync is repeated after the server refused a change that the user is not allowed to do
const maxRefusedChangeRetries = 10;

class SyncResult {
  final bool success;
  final String? message;

  const SyncResult({
    required this.success,
    this.message,
  });
}

enum SyncStatusType { syncing, success, failed }

/// Progress of a sync with the server. Only emitted for syncs that actually contact the server.
class SyncStatus {
  final SyncStatusType type;

  /// Error message if [type] is [SyncStatusType.failed]
  final String? message;

  const SyncStatus(this.type, [this.message]);
}

/// Credentials that give calendar apps read and write access to the timeblocks via CalDAV.
/// The username is the userId of the account.
class CalDavSession {
  final int sessionId;
  final String description;
  final String password;
  final DateTime expires;

  const CalDavSession({
    required this.sessionId,
    required this.description,
    required this.password,
    required this.expires,
  });

  factory CalDavSession.fromJson(Map<String, dynamic> json) => CalDavSession(
        sessionId: (json['sessionId'] as num).toInt(),
        description: json['description'] as String? ?? '',
        password: json['token'] as String,
        expires: DateTime.fromMillisecondsSinceEpoch((json['expires'] as num).toInt()),
      );
}

/// A device that is connected to the sync account
class DeviceSession {
  final int sessionId;
  final String description;
  final DateTime? lastSync;
  final DateTime expires;

  /// Whether this is the session of this device
  final bool isCurrent;

  const DeviceSession({
    required this.sessionId,
    required this.description,
    required this.lastSync,
    required this.expires,
    required this.isCurrent,
  });

  factory DeviceSession.fromJson(Map<String, dynamic> json) {
    final lastSync = (json['lastSync'] as num?)?.toInt();
    return DeviceSession(
      sessionId: (json['sessionId'] as num).toInt(),
      description: json['description'] as String? ?? '',
      lastSync: lastSync == null || lastSync == 0 ? null : DateTime.fromMillisecondsSinceEpoch(lastSync),
      expires: DateTime.fromMillisecondsSinceEpoch((json['expires'] as num).toInt()),
      isCurrent: json['isCurrent'] == 1,
    );
  }
}

/// Credentials of an account and the payment state that the server reported for it
typedef SyncCredentials = ({int userId, String token, CloudPaymentState payment});
typedef JoinRequest = ({String joinSecret, String joinCode});

/// Removes surrounding whitespace and trailing slashes of [url]
String cleanServerUrl(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

/// Turns a domain name (e.g. `example.com`) into a server url. Defaults to https if no scheme is provided.
String serverUrlFromDomain(String domain) {
  final url = cleanServerUrl(domain);
  return url.contains('://') ? url : 'https://$url';
}

class SyncService {
  final AppDatabase db;
  WebService web;

  /// Stores the app user ids that the sync account and its team lend this client (see [PurchaseSource])
  final PurchaseService purchaseService;

  /// Called whenever the borrowed app user ids changed, so that the Pro state is checked again
  final void Function()? onPurchaseIdsChanged;

  /// Name of this device that is shown to the user on other devices
  final Future<String> Function() getDeviceName;
  Timer? _scheduledTimer;
  StreamSubscription? _updateSubscription;
  bool _isSyncing = false;
  Future<SyncResult>? _currentSync;
  final _statusController = StreamController<SyncStatus>.broadcast();
  SyncStatus? _status;
  final _assignedTasksController = StreamController<List<Task>>.broadcast();

  SyncService({
    required this.db,
    WebService? web,
    ValueSerializer? serializer,
    bool autoInit = true,
    this.getDeviceName = device_name.getDeviceName,
    PurchaseService? purchaseService,
    this.onPurchaseIdsChanged,
  })  : web = web ?? WebService(),
        purchaseService = purchaseService ?? createPurchaseService(db.settingsDao) {
    if (autoInit) {
      start();
    }
  }

  bool get isSyncing => _isSyncing;
  bool get isScheduled => _scheduledTimer != null && _scheduledTimer!.isActive;

  /// Emits whenever a sync with the server starts, succeeds or fails
  Stream<SyncStatus> get statusStream => _statusController.stream;

  /// The last emitted status of [statusStream], null if no sync with the server happened yet
  SyncStatus? get status => _status;

  /// Emits the open tasks that other devices or team members assigned to the user, after the sync that received them
  /// (see [Task.assignedTo]). Tasks that were already assigned to the user are not emitted again.
  Stream<List<Task>> get assignedTasksStream => _assignedTasksController.stream;

  /// Syncs right away and then whenever relevant data changes. Does nothing if it was already started.
  void start() {
    if (_updateSubscription != null) {
      return;
    }
    // 1. When server sync is enabled, the app should start syncing every time it is opened.
    sync();

    // 2. Every time an entry is added or changed in the database, schedule a sync for next minute.
    _updateSubscription = db.tableUpdates().listen((updates) async {
      final hasRelevantUpdates = updates.any((u) => tablesToSync.containsKey(u.table));
      if (hasRelevantUpdates) {
        await scheduleSyncToSoon();
      }
    });
  }

  Future<SyncState?> getSyncState() async {
    return db.syncStates.getSyncState();
  }

  /// Enables or disables syncing without changing the connection
  Future<void> setEnabled(bool enabled) => db.syncStates.setEnabled(enabled);

  /// Extracts the credentials of a login like response
  SyncCredentials _parseCredentials(dynamic response) {
    if (response is Map) {
      final userId = (response['userId'] as num?)?.toInt();
      final token = response['token'] as String?;
      // Self hosted servers do not send a payment state, the cloud server sends 0 if there is no demo period
      final demoExpiresDate = (response['demoExpiresDate'] as num?)?.toInt() ?? 0;
      db.settingsDao.saveString(SettingsKey.userLabel, response['userLabel']);
      final payment = CloudPaymentState(
        demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      );
      if (userId != null && token != null) {
        return (userId: userId, token: token, payment: payment);
      }
    }
    throw Exception(getAppLocalizations().unknownError);
  }

  /// Saves [credentials] as new, enabled sync state. Previously synced data is synced again with the new account.
  Future<void> saveCredentials(SyncCredentials credentials, {String? url, bool cloudSync = false}) async {
    // The purchase ids of the new account are loaded with the next sync
    await _removeBorrowedPurchaseIds(includingUser: true);
    await db.syncStates.saveConnection(
      url: url == null ? null : cleanServerUrl(url),
      cloudSync: cloudSync,
      userId: credentials.userId,
      token: credentials.token,
    );
    if (cloudSync) {
      await db.syncStates.saveCloudPaymentState(credentials.payment);
    }
  }

  /// Removes the credentials of this device and its session on the server. No synced data is deleted.
  /// Returns false if the session could not be deleted on the server (e.g. because it was not reachable).
  /// The credentials are removed in any case.
  Future<bool> disconnect() async {
    cancelScheduledSync();
    final state = await getSyncState();
    var sessionDeleted = true;
    if (state != null && state.hasCredentials) {
      try {
        await _sendAuthenticated(state, '/api/session/deleteCurrent');
      } on ServerException {
        // The server only refuses if the session is invalid already
      } catch (_) {
        sessionDeleted = false;
      }
    }
    await db.syncStates.clearCredentials();
    await _removeBorrowedPurchaseIds(includingUser: true);
    return sessionDeleted;
  }

  /// Sends the optional [email] of the account of [state] to the server and stores it locally.
  /// An empty [email] removes the stored address.
  Future<void> saveEmail(SyncState state, String email) async {
    final trimmedEmail = email.trim();
    await _sendAuthenticated(state, '/api/user/saveSyncEmail', {'email': trimmedEmail});
    await db.syncStates.saveEmail(trimmedEmail);
  }

  /// Creates a new user on the server of [baseUrl]
  Future<SyncCredentials> createUser(String baseUrl) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/user/createUser', {
      'description': await getDeviceName(),
    });
    return _parseCredentials(response);
  }

  // Joining the user of another device. The new device requests to join, the existing device searches for the join code
  // and approves the request, then the new device accepts the approved request.

  /// Requests to join a user on the server of [baseUrl]. The join code has to be entered on the existing device.
  Future<JoinRequest> requestJoin(String baseUrl) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/join/request', {
      'newDescription': await getDeviceName(),
    }) as Map;
    return (joinSecret: response['joinSecret'] as String, joinCode: response['joinCode'] as String);
  }

  /// Returns the description of the existing device once it approved the request of [joinSecret], null before that
  Future<String?> getJoinStatus(String baseUrl, String joinSecret) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/join/status', {'joinSecret': joinSecret}) as Map;
    return response['approved'] == true ? response['existingDescription'] as String? ?? '' : null;
  }

  /// Accepts the approved request of [joinSecret] and returns the credentials of the user of the existing device
  Future<SyncCredentials> acceptJoin(String baseUrl, String joinSecret) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/join/accept', {'joinSecret': joinSecret});
    return _parseCredentials(response);
  }

  /// Requests to join the user with [email] on the server of [baseUrl]. The server sends the join code to [email],
  /// which has to be passed to [approveJoinByEmail] together with the returned join secret.
  Future<String> requestJoinByEmail(String baseUrl, String email) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/join/requestEmail', {
      'email': email.trim(),
      'newDescription': await getDeviceName(),
    }) as Map;
    return response['joinSecret'] as String;
  }

  /// Returns the credentials of the user if [joinCode] is the code that was sent via email for [joinSecret]
  Future<SyncCredentials> approveJoinByEmail(String baseUrl, String joinSecret, String joinCode) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/join/approveEmail', {
      'joinSecret': joinSecret,
      'joinCode': joinCode,
    });
    return _parseCredentials(response);
  }

  Future<void> rejectJoin(String baseUrl, String joinSecret) async {
    await web.send('${cleanServerUrl(baseUrl)}/api/join/reject', {'joinSecret': joinSecret});
  }

  /// Claims the join request of [joinCode] for the user of [state] and returns the description of the new device
  Future<String> searchDevice(SyncState state, String joinCode) async {
    final response = await _sendAuthenticated(state, '/api/join/search', {'joinCode': joinCode}) as Map;
    return response['newDescription'] as String? ?? '';
  }

  /// Approves the join request of [joinCode] that was claimed by [searchDevice]
  Future<void> approveDevice(SyncState state, String joinCode) async {
    await _sendAuthenticated(state, '/api/join/approve', {
      'joinCode': joinCode,
      'existingDescription': await getDeviceName(),
    });
  }

  /// Applies the subscription of [purchaseId] (the own app user id, bought in [shop], see `revenueCatShop`) to the
  /// account of [state]. It is removed from any other account. The cloud server checks the subscription right away:
  /// the payment state it reports is saved, and the app syncs.
  Future<void> setPurchaseId(SyncState state, String purchaseId, String shop) async {
    final response = await _sendAuthenticated(state, '/api/user/setPurchaseId', {'purchaseId': purchaseId, 'shop': shop});
    if (!state.cloudSync || response is! Map) {
      return;
    }
    final demoExpiresDate = (response['demoExpiresDate'] as num?)?.toInt() ?? 0;
    final payment = CloudPaymentState(
      demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      // Whether the account is still locked is only known after the next sync
      paymentExpired: state.payment?.paymentExpired ?? false,
    );
    await db.syncStates.saveCloudPaymentState(payment);
    // E.g. the sync that was started after connecting the account may still be running
    await syncAfterCurrent();
  }

  /// Applies the team subscription of [purchaseId] (the own app user id, bought in [shop], see `revenueCatShop`) to the
  /// team of [state] (admins only). The cloud server checks the subscription right away. Syncs afterward if the account
  /// is locked, since the subscription unlocks the cloud sync of all members. Returns whether the cloud server found an
  /// active team subscription, null for self hosted servers.
  Future<bool?> setTeamPurchaseId(SyncState state, String purchaseId, String shop) async {
    final response = await _sendAuthenticated(state, '/api/team/setPurchaseId', {'purchaseId': purchaseId, 'shop': shop});
    if (response is! Map) {
      return null;
    }
    final hasTeamPayment = response['hasTeamPayment'] == true;
    if (hasTeamPayment && (state.payment?.paymentExpired ?? false)) {
      await syncAfterCurrent();
    }
    return hasTeamPayment;
  }

  /// The purchase ids of the account of [state] and of its team (see [PurchaseSource])
  Future<({String? user, String? team})> getPurchaseIds(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/user/getPurchaseIds');
    return response is Map
        ? (user: response['user'] as String?, team: response['team'] as String?)
        : (user: null, team: null);
  }

  /// Loads the borrowed app user ids (see [getPurchaseIds]) if [purchaseIdVersion] (see `Session.purchaseIdVersion`
  /// of the server) changed since they were loaded. Skipped while the own app user id unlocks Pro, since they are
  /// not needed then. Null [purchaseIdVersion]s (of older servers) are ignored.
  Future<void> _updateBorrowedPurchaseIds(SyncState state, int? purchaseIdVersion) async {
    if (purchaseIdVersion == null || await purchaseService.hasOwnPro()) {
      return;
    }
    if (await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion) == purchaseIdVersion) {
      return;
    }
    final purchaseIds = await getPurchaseIds(state);
    final changed = await purchaseService.saveBorrowedAppUserIds(user: purchaseIds.user, team: purchaseIds.team);
    await db.settingsDao.saveInt(SettingsKey.purchaseIdVersion, purchaseIdVersion);
    if (changed) {
      onPurchaseIdsChanged?.call();
    }
  }

  /// Removes the app user ids that the team (and the sync account if [includingUser]) lent this client, e.g. after
  /// leaving them. They are loaded again with the next sync.
  Future<void> _removeBorrowedPurchaseIds({required bool includingUser}) async {
    final changed = await purchaseService.removeBorrowedAppUserIds(user: includingUser, team: true);
    await db.settingsDao.saveInt(SettingsKey.purchaseIdVersion, null);
    if (changed) {
      onPurchaseIdsChanged?.call();
    }
  }

  Future<dynamic> _sendAuthenticated(SyncState state, String path, [Map<String, dynamic> body = const {}]) {
    return web.send('${cleanServerUrl(state.url)}$path', {
      'userId': state.userId,
      'token': state.token,
      ...body,
    });
  }

  /// All share links of the project [projectIdHash] (see [ProjectShare])
  Future<List<ProjectShare>> loadProjectShares(SyncState state, String projectIdHash) async {
    final response = await _sendAuthenticated(state, '/api/share/list', {'projectIdHash': projectIdHash}) as Map;
    return [
      for (final share in response['shares'] as List<dynamic>) ProjectShare.fromJson(Map<String, dynamic>.from(share as Map)),
    ];
  }

  /// Creates a share link for the personal project [projectIdHash], which has to be uploaded already
  Future<ProjectShare> createProjectShare(SyncState state, String projectIdHash, SharePermissions permissions, {DateTime? expires}) async {
    final response = await _sendAuthenticated(state, '/api/share/create', {
      'projectIdHash': projectIdHash,
      'canCreate': permissions.canCreate,
      'canEdit': permissions.canEdit,
      'canDelete': permissions.canDelete,
      'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return ProjectShare.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Changes the permissions and the expiry date of a share link. [expires] is kept if [changeExpires] is false
  Future<ProjectShare> updateProjectShare(
    SyncState state,
    int projectShareId, {
    SharePermissions? permissions,
    bool changeExpires = false,
    DateTime? expires,
  }) async {
    final response = await _sendAuthenticated(state, '/api/share/update', {
      'projectShareId': projectShareId,
      if (permissions != null) ...{
        'canCreate': permissions.canCreate,
        'canEdit': permissions.canEdit,
        'canDelete': permissions.canDelete,
      },
      if (changeExpires) 'expires': expires?.millisecondsSinceEpoch,
    }) as Map;
    return ProjectShare.fromJson(Map<String, dynamic>.from(response['share'] as Map));
  }

  /// Deletes a share link, so it stops working
  Future<void> deleteProjectShare(SyncState state, int projectShareId) async {
    await _sendAuthenticated(state, '/api/share/delete', {'projectShareId': projectShareId});
  }

  Future<List<DeviceSession>> getDeviceSessions(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/session/list') as List<dynamic>? ?? [];
    return response.map((json) => DeviceSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Removes the access of another device of the account
  Future<void> deleteDeviceSession(SyncState state, int sessionId) async {
    await _sendAuthenticated(state, '/api/session/delete', {'sessionId': sessionId});
  }

  Future<List<CalDavSession>> getCalDavSessions(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/caldavSession/list') as List<dynamic>? ?? [];
    return response.map((json) => CalDavSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<CalDavSession> createCalDavSession(SyncState state, String description) async {
    final response = await _sendAuthenticated(state, '/api/caldavSession/create', {'description': description});
    return CalDavSession.fromJson(response as Map<String, dynamic>);
  }

  Future<void> deleteCalDavSession(SyncState state, int sessionId) async {
    await _sendAuthenticated(state, '/api/caldavSession/delete', {'sessionId': sessionId});
  }

  // Teams. A user requests to join a team, an admin of the team searches for the join code and approves the request,
  // which adds the user to the team. The team entries are loaded by the next sync (see [_updateTeam]).

  /// Saves the name of the user that is shown to the other team members
  Future<void> saveUserLabel(SyncState state, String userLabel) async {
    final trimmed = userLabel.trim();
    await _sendAuthenticated(state, '/api/user/setUserLabel', {'userLabel': trimmed});
    await db.teamStates.saveUserLabel(trimmed);
  }

  /// Requests to join a team. The returned join code has to be entered by an admin of the team
  Future<TeamJoinRequest> requestTeam(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/team/request') as Map;
    final request = TeamJoinRequest(
      joinSecret: response['joinSecret'] as String,
      joinCode: response['joinCode'] as String,
      date: clock.now(),
    );
    await db.teamStates.saveJoinRequest(request);
    return request;
  }

  /// Removes the join request of this user (from the server and locally)
  Future<void> cancelTeamRequest(SyncState state, TeamJoinRequest request) async {
    await _sendAuthenticated(state, '/api/team/cancel', {'joinSecret': request.joinSecret});
    await db.teamStates.saveJoinRequest(null);
  }

  /// Creates a team with this user as admin
  Future<void> createTeam(SyncState state, String teamLabel) async {
    await _sendAuthenticated(state, '/api/team/createTeam', {'teamLabel': teamLabel.trim()});
    await syncAfterCurrent();
  }

  /// Leaves the team. The team projects are deleted by the next sync (see [_updateTeam])
  Future<void> leaveTeam(SyncState state) async {
    await _sendAuthenticated(state, '/api/team/leaveTeam');
    await syncAfterCurrent();
  }

  /// Loads the name and members of the team from the server and saves them (see [TeamStates.getTeamInfo])
  Future<TeamInfo> loadTeamInfo(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/team/getInfo') as Map;
    final info = TeamInfo.fromJson(Map<String, dynamic>.from(response));
    await db.teamStates.saveTeamInfo(info);
    return info;
  }

  Future<void> setTeamLabel(SyncState state, String teamLabel) async {
    await _sendAuthenticated(state, '/api/team/setLabel', {'teamLabel': teamLabel.trim()});
  }

  /// Claims the team request of [joinCode] and returns the name of the requesting user (admins only)
  Future<String> searchTeamRequest(SyncState state, String joinCode) async {
    final response = await _sendAuthenticated(state, '/api/team/search', {'joinCode': joinCode}) as Map;
    return response['newDescription'] as String? ?? '';
  }

  /// Approves the team request of [joinCode] that was claimed by [searchTeamRequest]
  Future<void> approveTeamRequest(SyncState state, String joinCode) async {
    await _sendAuthenticated(state, '/api/team/approve', {'joinCode': joinCode});
  }

  /// Sets all [permissions] of the member [targetUserId]. Syncs if they were the own permissions
  Future<void> setTeamPermissions(SyncState state, int targetUserId, TeamPermissions permissions) async {
    await _sendAuthenticated(state, '/api/team/setPermission', {
      'targetUserId': targetUserId,
      'permissions': permissions.toJson(),
    });
    if (targetUserId == state.userId) {
      await syncAfterCurrent();
    }
  }

  Future<void> removeTeamMember(SyncState state, int targetUserId) async {
    await _sendAuthenticated(state, '/api/team/removeUser', {'targetUserId': targetUserId});
  }

  Future<void> scheduleSyncToSoon() async {
    try {
      final enabledStates = await db.syncStates.getSyncState();
      if (!(enabledStates?.enabled ?? false)) {
        return;
      }
      cancelScheduledSync();

      _scheduledTimer = Timer(const Duration(seconds: 5), () async {
        _scheduledTimer = null;
        await sync();
      });
    } catch (e) {
      debugPrint('Error scheduling sync: $e');
    }
  }

  void cancelScheduledSync() {
    _scheduledTimer?.cancel();
    _scheduledTimer = null;
  }

  void _emitStatus(SyncStatus status) {
    _status = status;
    // A running sync may finish after the service was disposed
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }

  /// Syncs once the current sync (if any) is finished, so that changes on the server are received for sure
  Future<SyncResult> syncAfterCurrent() async {
    await _currentSync;
    return sync();
  }

  Future<SyncResult> sync() {
    if (_isSyncing) {
      return Future.value(SyncResult(success: false, message: getAppLocalizations().syncInProgress));
    }
    final current = _sync();
    _currentSync = current;
    return current;
  }

  Future<SyncResult> _sync() async {
    _isSyncing = true;
    try {
      final syncState = await db.syncStates.getSyncState();
      if (syncState == null || !syncState.enabled || syncState.url.trim().isEmpty) {
        return const SyncResult(success: true);
      }

      _emitStatus(const SyncStatus(SyncStatusType.syncing));
      final result = await _syncServer(syncState);
      _emitStatus(result.success
          ? const SyncStatus(SyncStatusType.success)
          : SyncStatus(SyncStatusType.failed, result.message));
      return result;
    } catch (e) {
      _emitStatus(SyncStatus(SyncStatusType.failed, e.toString()));
      return SyncResult(success: false, message: e.toString());
    } finally {
      _isSyncing = false;
    }
  }

  /// All entries that have to be uploaded (see [SyncableTable.needsUpload]), projects first
  Future<List<_LocalChange>> _getChangesToUpload() async {
    final changes = <_LocalChange>[];
    for (final MapEntry(key: table, value: getDao) in tablesToSync.entries) {
      final dao = getDao(db);
      for (final entry in await dao.getEntriesToUpload()) {
        final json = await dao.toServerJson(entry);
        changes.add((table: table, json: json, markUploaded: () => dao.markUploaded(entry)));
      }
    }
    return changes;
  }

  /// Groups [changes] by table, in the format of the updates of a sync request
  Map<String, List<dynamic>> _groupByTable(List<_LocalChange> changes) {
    final updates = {for (final table in tablesToSync.keys) table: <dynamic>[]};
    for (final change in changes) {
      updates[change.table]!.add(change.json);
    }
    return updates;
  }

  /// Every request uploads up to [maxUploadEntries] changed entries (and deletions) and receives the next changes of
  /// the server. Requests are repeated until everything was uploaded and the server has no more changes.
  /// Progress is saved after every request, so an interrupted sync continues where it stopped.
  Future<SyncResult> _syncServer(SyncState state, [int refusedChanges = 0]) async {
    final changes = await _getChangesToUpload();
    final deletions = await db.deletionDao.getAllDeletions();
    final baseUrl = cleanServerUrl(state.url);
    var cursor = state.syncCursor;
    final assignedTaskHashes = <String>{};

    try {
      var uploadedChanges = 0;
      var uploadedDeletions = 0;
      var hasMore = false;
      int? purchaseIdVersion;
      do {
        final changesBatch = changes.skip(uploadedChanges).take(maxUploadEntries).toList();
        final deletionsBatch = deletions.skip(uploadedDeletions).take(maxUploadEntries).toList();
        final data = await web.send('$baseUrl/api/sync', {
          'userId': state.userId,
          'token': state.token,
          'cursor': cursor,
          'updates': _groupByTable(changesBatch),
          'deletions': deletionsBatch.map((d) => d.toJson()).toList(),
        });
        if (data != null) {
          // Before the updates are applied, so team projects of a new team are not deleted with the ones of the old team
          await _updateTeam(state, data);
          assignedTaskHashes.addAll(await _findNewlyAssignedTasks(data, state.userId));
          await _applyServerData(data);
        }

        for (final change in changesBatch) {
          await change.markUploaded();
        }
        await db.deletionDao.deleteDeletionsByIds(deletionsBatch.map((d) => d.id).toList());
        final newCursor = (data?['cursor'] as num?)?.toInt();
        if (newCursor != null) {
          cursor = newCursor;
          await db.syncStates.updateSyncCursor(newCursor);
        }
        hasMore = data?['hasMore'] == true;
        purchaseIdVersion = (data?['purchaseIdVersion'] as num?)?.toInt() ?? purchaseIdVersion;
        uploadedChanges += changesBatch.length;
        uploadedDeletions += deletionsBatch.length;
      } while (uploadedChanges < changes.length || uploadedDeletions < deletions.length || hasMore);

      await db.syncStates.updateLastSync(clock.now());
      if (state.payment?.paymentExpired ?? false) {
        // The server accepts syncs again, so the payment is valid
        await db.syncStates.setCloudPaymentExpired(false);
      }
      try {
        await _updateBorrowedPurchaseIds(state, purchaseIdVersion);
      } catch (e) {
        // Loaded again with the next sync, since the version is only saved afterward
        debugPrint('Could not load the purchase ids: $e');
      }
      await _emitAssignedTasks(assignedTaskHashes, state.userId);
      return SyncResult(success: true);
    } catch (e) {
      if (e is ServerException) {
        switch (e.errorKey) {
          case 'errorNoPermission':
            await db.syncStates.clearCredentials();
            await _removeBorrowedPurchaseIds(includingUser: true);
          case 'errorPaymentExpired':
            await db.syncStates.setCloudPaymentExpired(true);

            if (e.data != null && e.data is Map<String, dynamic>) {
              _updateTeam(state, e.data);
              _updateBorrowedPurchaseIds(state, 0);
            }
          case 'errorNoEntryPermission' when e.data is Map && refusedChanges < maxRefusedChangeRetries:
            // The user is not allowed to change the entry anymore (e.g. because they were demoted while offline).
            // Nothing of this request was saved by the server, so the stored entry is restored and the sync continues
            final data = e.data as Map<String, dynamic>;
            await _applyServerData(data, overwrite: true);
            return _syncServer((await db.syncStates.getSyncState()) ?? state, refusedChanges + 1);
        }
      }
      return SyncResult(success: false, message: e.toString());
    }
  }

  /// The syncIdHashes of the open tasks in the updates of [data] that are assigned to [userId], but are not assigned to
  /// them locally yet. Has to be called before [data] is applied.
  Future<Set<String>> _findNewlyAssignedTasks(Map<String, dynamic> data, int? userId) async {
    final entries = (data['updates'] as Map<String, dynamic>?)?[tasksTable] as List<dynamic>? ?? const [];
    final syncIdHashes = <String>{};
    if (userId == null) return syncIdHashes;
    for (final entryJson in entries) {
      try {
        final entry = jsonDecode(entryJson) as Map<String, dynamic>;
        if ((entry['assignedTo'] as num?)?.toInt() != userId || entry['isDone'] == true) continue;
        final syncIdHash = entry['syncIdHash'] as String;
        final existing = await db.taskDao.getEntryBySyncIdHash(syncIdHash);
        if (existing?.assignedTo != userId) {
          syncIdHashes.add(syncIdHash);
        }
      } catch (_) {
        // Malformed entries are skipped by _applyServerData as well
      }
    }
    return syncIdHashes;
  }

  /// Emits the tasks of [syncIdHashes] on [assignedTasksStream] that are still open and assigned to [userId]
  /// (an entry of the server is not applied if the local one is newer)
  Future<void> _emitAssignedTasks(Set<String> syncIdHashes, int? userId) async {
    if (syncIdHashes.isEmpty) return;
    final tasks = <Task>[];
    for (final syncIdHash in syncIdHashes) {
      final task = await db.taskDao.getEntryBySyncIdHash(syncIdHash);
      if (task != null && task.assignedTo == userId && !task.isDone) {
        tasks.add(task);
      }
    }
    if (tasks.isNotEmpty && !_assignedTasksController.isClosed) {
      _assignedTasksController.add(tasks);
    }
  }

  /// Compares the team that the server reported in [data] with the team of the last sync.
  /// If the team changed, the projects of the old team are deleted and all entries of the new team are loaded.
  Future<void> _updateTeam(SyncState state, Map<String, dynamic> data) async {
    final teamId = (data['teamId'] as num?)?.toInt();
    final permissions = TeamPermissions.tryFromJson(data['permissions']);
    final team = await db.teamStates.getTeamState();
    if (teamId == team.teamId) {
      if (permissions != team.permissions) {
        await _applyChangedPermissions(state, team.permissions, permissions);
        await db.teamStates.savePermissions(permissions);
      }
      return;
    }
    if (team.teamId != null) {
      await db.projectDao.deleteTeamProjects();
      await _removeBorrowedPurchaseIds(includingUser: false);
    }
    if (teamId != null) {
      await _applyServerData(await _sendAuthenticated(state, '/api/team/getJoinInfo') as Map<String, dynamic>);
    }
    await db.teamStates.saveTeam(teamId: teamId, permissions: permissions);
  }

  /// The server only sends changes, so entries of other members are removed if they can not be read anymore,
  /// and all entries of the team are loaded again if a table can be read now.
  Future<void> _applyChangedPermissions(SyncState state, TeamPermissions? oldPermissions, TeamPermissions? newPermissions) async {
    final before = oldPermissions ?? const TeamPermissions();
    final after = newPermissions ?? const TeamPermissions();
    var canReadMore = false;
    for (final MapEntry(key: table, value: getDao) in tablesToSync.entries) {
      if (before.canRead(table) && !after.canRead(table)) {
        await getDao(db).silentlyDeleteTeamEntriesOfOthers(state.userId);
      } else if (!before.canRead(table) && after.canRead(table)) {
        canReadMore = true;
      }
    }
    if (canReadMore) {
      await _applyServerData(await _sendAuthenticated(state, '/api/team/getJoinInfo') as Map<String, dynamic>);
    }
  }

  /// Saves the entries and deletions of a sync response. If [overwrite] is true, local entries are replaced even if
  /// they are newer and pending deletions of them are removed (e.g. to restore entries the user can not change).
  Future<void> _applyServerData(Map<String, dynamic> data, {bool overwrite = false}) async {
    Map<String, dynamic> updates = data['updates'] ?? {};
    List<dynamic> deletions = data['deletions'] ?? [];

    for (final entry in updates.entries) {
      final tableName = entry.key.toLowerCase();
      final entries = entry.value as List<dynamic>;

      if (tablesToSync.containsKey(tableName)) {
        final getDao = tablesToSync[tableName]!;
        for(final entryJson in entries) {
          final dao = getDao(db);
          try {
            final dbEntry = await dao.upsertServerJson(jsonDecode(entryJson) as Map<String, dynamic>, overwrite: overwrite);
            if (overwrite) {
              // A restored entry must not be deleted on the server by a pending deletion of it
              await db.deletionDao.deleteDeletionsBySyncIdHash(dao.getSyncIdHash(dbEntry));
            }
          }
          catch(e) {
            debugPrint('JSON is malformed: \n$entryJson\n$e');
          }
        }
      }
    }

    for(final deletion in deletions) {
      final tableName = deletion['tableName'];
      final syncIdHash = deletion['syncIdHash'];
      final getDao = tablesToSync[tableName]!;
      // Team deletions are also created when an entry is moved out of the team. Its creator keeps the entry.
      await getDao(db).silentlyDeleteEntryBySyncIdHash(syncIdHash, onlyTeam: deletion['teamId'] != null);
    }

    // Other devices may have sent open recordings from previous days
    await db.recordingDao.splitOpenRecordingsSpanningMidnight();
  }

  void dispose() {
    cancelScheduledSync();
    _updateSubscription?.cancel();
    _statusController.close();
    _assignedTasksController.close();
  }
}
