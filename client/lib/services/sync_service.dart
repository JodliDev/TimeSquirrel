import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'device_name.dart' as device_name;
import '../database/database.dart';
import '../database/syncable_dao.dart';

final tablesToSync = <String, SyncableDao Function(AppDatabase db)>{
  'projects': (AppDatabase db) {return db.projectDao;},
  'timeblocks': (AppDatabase db) {return db.timeblockDao;},
  'recordings': (AppDatabase db) {return db.recordingDao;},
  'tasks': (AppDatabase db) {return db.taskDao;},
};

const maxUploadEntries = 100;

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
typedef SyncCredentials = ({int userId, String userToken, String token, CloudPaymentState payment});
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

  /// Name of this device that is shown to the user on other devices
  final Future<String> Function() getDeviceName;
  Timer? _scheduledTimer;
  StreamSubscription? _updateSubscription;
  bool _isSyncing = false;
  final _statusController = StreamController<SyncStatus>.broadcast();
  SyncStatus? _status;

  SyncService({
    required this.db,
    WebService? web,
    ValueSerializer? serializer,
    bool autoInit = true,
    this.getDeviceName = device_name.getDeviceName,
  }) : web = web ?? WebService() {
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
        await scheduleSyncForNextMinute();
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
      final userToken = response['userToken'] as String?;
      final token = response['token'] as String?;
      // Self hosted servers do not send a payment state, the cloud server sends 0 if there is no demo period
      final demoExpiresDate = (response['demoExpiresDate'] as num?)?.toInt() ?? 0;
      final payment = CloudPaymentState(
        isDemo: response['isDemo'] == true,
        demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      );
      if (userId != null && userToken != null && token != null) {
        return (userId: userId, userToken: userToken, token: token, payment: payment);
      }
    }
    throw Exception(getAppLocalizations().unknownError);
  }

  /// Saves [credentials] as new, enabled sync state. Previously synced data is synced again with the new account.
  Future<void> saveCredentials(SyncCredentials credentials, {String? url, bool cloudSync = false}) async {
    await db.syncStates.saveConnection(
      url: url == null ? null : cleanServerUrl(url),
      cloudSync: cloudSync,
      userId: credentials.userId,
      userToken: credentials.userToken,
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
        await _sendAuthenticated(state, '/api/sessions/deleteCurrent');
      } on ServerException {
        // The server only refuses if the session is invalid already
      } catch (_) {
        sessionDeleted = false;
      }
    }
    await db.syncStates.clearCredentials();
    return sessionDeleted;
  }

  /// Sends the optional [email] of the account of [state] to the server and stores it locally.
  /// An empty [email] removes the stored address.
  Future<void> saveEmail(SyncState state, String email) async {
    final trimmedEmail = email.trim();
    await _sendAuthenticated(state, '/api/saveSyncEmail', {'email': trimmedEmail});
    await db.syncStates.saveEmail(trimmedEmail);
  }

  /// Creates a new user on the server of [baseUrl]
  Future<SyncCredentials> createUser(String baseUrl) async {
    final response = await web.send('${cleanServerUrl(baseUrl)}/api/createUser', {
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

  /// Lets the cloud server check the subscription of the account of [state] after it was bought or restored in
  /// [shop] (see `revenueCatShop`). Saves the payment state that the server reports and syncs if the payment is valid.
  Future<CloudPaymentState> confirmCloudPayment(SyncState state, String shop) async {
    final response = await _sendAuthenticated(state, '/api/payment/confirmCloudPayment', {'shop': shop});
    final demoExpiresDate = response is Map ? (response['demoExpiresDate'] as num?)?.toInt() ?? 0 : 0;
    final payment = CloudPaymentState(
      isDemo: response is Map && response['isDemo'] == true,
      demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      // Whether the account is still locked is only known after the next sync
      paymentExpired: state.payment?.paymentExpired ?? false,
    );
    await db.syncStates.saveCloudPaymentState(payment);
    await sync();
    return (await db.syncStates.getCloudPaymentState());
  }

  Future<dynamic> _sendAuthenticated(SyncState state, String path, [Map<String, dynamic> body = const {}]) {
    return web.send('${cleanServerUrl(state.url)}$path', {
      'userId': state.userId,
      'token': state.token,
      ...body,
    });
  }

  Future<List<DeviceSession>> getDeviceSessions(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/sessions/list') as List<dynamic>? ?? [];
    return response.map((json) => DeviceSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Removes the access of another device of the account
  Future<void> deleteDeviceSession(SyncState state, int sessionId) async {
    await _sendAuthenticated(state, '/api/sessions/delete', {'sessionId': sessionId});
  }

  Future<List<CalDavSession>> getCalDavSessions(SyncState state) async {
    final response = await _sendAuthenticated(state, '/api/caldavSessions/list') as List<dynamic>? ?? [];
    return response.map((json) => CalDavSession.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<CalDavSession> createCalDavSession(SyncState state, String description) async {
    final response = await _sendAuthenticated(state, '/api/caldavSessions/create', {'description': description});
    return CalDavSession.fromJson(response as Map<String, dynamic>);
  }

  Future<void> deleteCalDavSession(SyncState state, int sessionId) async {
    await _sendAuthenticated(state, '/api/caldavSessions/delete', {'sessionId': sessionId});
  }

  Future<void> scheduleSyncForNextMinute() async {
    try {
      final enabledStates = await db.syncStates.getSyncState();
      if (!(enabledStates?.enabled ?? false)) {
        return;
      }
      cancelScheduledSync();

      _scheduledTimer = Timer(const Duration(minutes: 1), () async {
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

  Future<SyncResult> sync() async {
    if (_isSyncing) {
      return SyncResult(success: false, message: getAppLocalizations().syncInProgress);
    }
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

  /// Splits [updates] into batches of at most [maxUploadEntries] entries, keeping the table structure.
  /// Always returns at least one (possibly empty) batch, so the server is contacted even without local changes.
  List<Map<String, List<dynamic>>> _splitIntoBatches(Map<String, List<dynamic>> updates) {
    Map<String, List<dynamic>> emptyBatch() => {for (final table in updates.keys) table: []};
    final batches = [emptyBatch()];
    var count = 0;
    for (final MapEntry(key: table, value: entries) in updates.entries) {
      for (final entry in entries) {
        if (count == maxUploadEntries) {
          batches.add(emptyBatch());
          count = 0;
        }
        batches.last[table]!.add(entry);
        count++;
      }
    }
    return batches;
  }

  Future<SyncResult> _syncServer(SyncState state) async {
    final syncStartTime = DateTime.now();
    final lastSync = state.lastSync ?? DateTime(1970);
    final updates = <String, List<dynamic>>{};

    // 1. Get all entries from all tables where lastChange is later than lastSync
    for (final table in tablesToSync.keys) {
      final dao = tablesToSync[table]!(db);
      final entries = await dao.getEntriesChangedAfter(lastSync);
      final list = [];
      for (final entry in entries) {
        list.add(await dao.mapToJson(entry));
      }
      updates[table] = list;
    }

    final deletionEntries = await db.deletionDao.getDeletionsAfter(lastSync);
    final deletions = deletionEntries.map((d) => d.toJson()).toList();

    final baseUrl = cleanServerUrl(state.url);

    try {
      // 2. Upload the entries in batches. lastSync is only updated once every batch was uploaded
      final batches = _splitIntoBatches(updates);
      for (var i = 0; i < batches.length; i++) {
        final isFirstBatch = i == 0;
        final payload = {
          'userId': state.userId,
          'token': state.token,
          // Later batches only need the server changes that happened since the first batch
          'lastSync': isFirstBatch ? state.lastSync?.millisecondsSinceEpoch : syncStartTime.millisecondsSinceEpoch,
          'updates': batches[i],
          'deletions': isFirstBatch ? deletions : [],
        };

        final data = await web.send('$baseUrl/api/sync', payload);
        if (data != null) {
          await _applyServerData(data);
        }
      }

      final deletionIds = deletionEntries.map((d) => d.id).toList();
      if (deletionIds.isNotEmpty) {
        await db.deletionDao.deleteDeletionsByIds(deletionIds);
      }

      // Update lastSync timestamp
      await db.syncStates.updateLastSync(syncStartTime);
      if (state.payment?.paymentExpired ?? false) {
        // The server accepts syncs again, so the payment is valid
        await db.syncStates.setCloudPaymentExpired(false);
      }
      return SyncResult(success: true);
    } catch (e) {
      if (e is ServerException) {
        switch (e.errorKey) {
          case 'errorNoPermission':
            await db.syncStates.clearCredentials();
          case 'errorPaymentExpired':
            await db.syncStates.setCloudPaymentExpired(true);
        }
      }
      return SyncResult(success: false, message: e.toString());
    }
  }

  Future<void> _applyServerData(Map<String, dynamic> data) async {
    Map<String, dynamic> updates = data['updates'] ?? {};
    List<dynamic> deletions = data['deletions'] ?? [];

    for (final entry in updates.entries) {
      final tableName = entry.key.toLowerCase();
      final entries = entry.value as List<dynamic>;

      if (tablesToSync.containsKey(tableName)) {
        final getDao = tablesToSync[tableName]!;
        for(final entryJson in entries) {
          final dao = getDao(db);
          final entry = jsonDecode(entryJson);
          try {
            final dbEntry = await dao.getFromJson(entry);
            await dao.upsertEntry(dbEntry);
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
      await getDao(db).silentlyDeleteEntryBySyncIdHash(syncIdHash);
    }

    // Other devices may have sent open recordings from previous days
    await db.recordingDao.splitOpenRecordingsSpanningMidnight();
  }

  void dispose() {
    cancelScheduledSync();
    _updateSubscription?.cancel();
    _statusController.close();
  }
}
