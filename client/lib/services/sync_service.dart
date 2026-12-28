import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'server_client.dart';
import 'purchase_id_service.dart';
import '../database/database.dart';
import '../database/syncable_dao.dart';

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

class SyncService {
  final AppDatabase db;
  final ServerClient server;

  /// The app user ids that the sync account and its team lend this client, updated after every sync
  late final PurchaseIdService purchaseIds;

  Timer? _scheduledTimer;
  StreamSubscription? _updateSubscription;
  bool _isSyncing = false;
  Future<SyncResult>? _currentSync;
  final _statusController = StreamController<SyncStatus>.broadcast();
  SyncStatus? _status;
  final _assignedTasksController = StreamController<List<Task>>.broadcast();

  SyncService({
    required this.db,
    ServerClient? server,
    ValueSerializer? serializer,
    bool autoInit = true,
    PurchaseIdService? purchaseIds,
  }) : server = server ?? ServerClient() {
    this.purchaseIds = purchaseIds ??
        PurchaseIdService(db: db, server: this.server, purchaseService: createPurchaseService(db.settingsDao));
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
  /// Tasks that were received while nobody listened (by the background sync) are emitted after the next sync.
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
        final data = await server.sendAuthenticated(state, '/api/sync', {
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
        await purchaseIds.updateBorrowedPurchaseIds(state, purchaseIdVersion);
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
            await purchaseIds.removeBorrowedPurchaseIds(includingUser: true);
          case 'errorPaymentExpired':
            await db.syncStates.setCloudPaymentExpired(true);

            if (e.data != null && e.data is Map<String, dynamic>) {
              _updateTeam(state, e.data);
              purchaseIds.updateBorrowedPurchaseIds(state, 0);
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
  /// (an entry of the server is not applied if the local one is newer), together with the ones that were stored before.
  /// They are only stored if nobody listens to the stream.
  Future<void> _emitAssignedTasks(Set<String> syncIdHashes, int? userId) async {
    final stored = await db.settingsDao.loadString(SettingsKey.unseenAssignedTasks);
    final unseen = {
      if (stored != null) ...(jsonDecode(stored) as List<dynamic>).cast<String>(),
      ...syncIdHashes,
    };
    if (unseen.isEmpty) return;
    if (!_assignedTasksController.hasListener) {
      if (syncIdHashes.isNotEmpty) {
        await db.settingsDao.saveString(SettingsKey.unseenAssignedTasks, jsonEncode(unseen.toList()));
      }
      return;
    }
    if (stored != null) {
      await db.settingsDao.deleteKey(SettingsKey.unseenAssignedTasks);
    }
    final tasks = <Task>[];
    for (final syncIdHash in unseen) {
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
      await purchaseIds.removeBorrowedPurchaseIds(includingUser: false);
    }
    if (teamId != null) {
      await _applyServerData(await server.sendAuthenticated(state, '/api/team/getJoinInfo') as Map<String, dynamic>);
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
      await _applyServerData(await server.sendAuthenticated(state, '/api/team/getJoinInfo') as Map<String, dynamic>);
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
          catch(e, stackTrace) {
            debugPrint('Could not save the entry of $tableName: $e\n$entryJson\n$stackTrace');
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
