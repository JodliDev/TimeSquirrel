import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import '../database/database.dart';
import '../database/syncable_dao.dart';

/// All synced tables. Server data is applied in this order,
/// so tables have to come after the tables they reference.
List<SyncableDao> getSyncableDaos(AppDatabase db) => [
  db.projectDao,
  db.timeblockDao,
  db.recordingDao,
  db.toDoDao,
  db.recordingToDoDao,
  db.timeblockToDoDao,
];

class SyncResult {
  final bool success;
  final String? message;
  final dynamic data;

  const SyncResult({
    required this.success,
    this.message,
    this.data,
  });
}

class SyncService {
  final AppDatabase db;
  WebService web;
  Timer? _scheduledTimer;
  StreamSubscription? _updateSubscription;
  bool _isSyncing = false;

  SyncService({
    required this.db,
    WebService? web,
    ValueSerializer? serializer,
    bool autoInit = true,
  }) : web = web ?? WebService() {
    if (autoInit) {
      _init();
    }
  }

  bool get isSyncing => _isSyncing;

  List<SyncableDao> get _daos => getSyncableDaos(db);

  Set<String> get _syncedSqlTableNames => {
    for (final dao in _daos) dao.getTableInfo().actualTableName,
    // Deletions are recorded in their own table
    db.deletions.actualTableName,
  };

  /// Finds the dao for [tableName] as used by the sync server.
  /// Also accepts the sql table name, which was used for deletions in the past.
  SyncableDao? _daoForTable(String tableName) {
    final name = tableName.toLowerCase();
    return _daos.where((dao) => dao.syncTableName == name).firstOrNull
        ?? _daos.where((dao) => dao.getTableInfo().actualTableName == name).firstOrNull;
  }
  bool get isScheduled => _scheduledTimer != null && _scheduledTimer!.isActive;

  void _init() {
    // 1. When server sync is enabled, the app should start syncing every time it is opened.
    sync();

    // 2. Every time an entry is added or changed in the database, schedule a sync for next minute.
    _updateSubscription = db.tableUpdates().listen((updates) async {
      // Table updates use the actual sql table names
      final hasRelevantUpdates = updates.any((u) => _syncedSqlTableNames.contains(u.table));
      if (hasRelevantUpdates) {
        await scheduleSyncForNextMinute();
      }
    });
  }

  Future<List<SyncState>> getAllSyncStates() async {
    return db.syncStateDao.getAllSyncStates();
  }

  Future<SyncState?> getPrimarySyncState() async {
    return db.syncStateDao.getPrimarySyncState();
  }

  Future<void> saveSyncState({
    required String url,
    required bool enabled,
    DateTime? lastSync,
    int? userId,
    String? token,
  }) async {
    await db.syncStateDao.savePrimarySyncState(
      url: url,
      enabled: enabled,
      lastSync: lastSync,
      userId: userId,
      token: token,
    );
  }

  Future<void> login(String serverUrl, String username, String password) async {
    final cleanUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final response = await web.send('$cleanUrl/login', {
      'username': username,
      'password': password,
    });

    if (response is Map) {
      final userId = (response['userId'] as num?)?.toInt();
      final token = response['token'] as String?;
      if (userId != null && token != null) {
        await db.syncStateDao.savePrimarySyncState(
          url: cleanUrl,
          enabled: true,
          userId: userId,
          token: token,
        );
      }
    }
  }

  Future<void> scheduleSyncForNextMinute() async {
    try {
      final enabledStates = await db.syncStateDao.getEnabledSyncStates();
      if (enabledStates.isEmpty) {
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

  Future<SyncResult> sync() async {
    if (_isSyncing) {
      return SyncResult(success: false, message: getAppLocalizations().syncInProgress);
    }
    _isSyncing = true;
    try {
      final enabledStates = await db.syncStateDao.getEnabledSyncStates();
      if (enabledStates.isEmpty) {
        return const SyncResult(success: true);
      }

      SyncResult serverError = SyncResult(success: true);
      for (final state in enabledStates) {
        if (state.url.trim().isEmpty) continue;
        final result = await _syncSingleServer(state);
        if (!result.success) {
          serverError = result;
        }
      }
      return serverError;
    } catch (e) {
      return SyncResult(success: false, message: e.toString());
    } finally {
      _isSyncing = false;
    }
  }

  Future<SyncResult> _syncSingleServer(SyncState state) async {
    final syncStartTime = DateTime.now();
    final lastSync = state.lastSync ?? DateTime(1970);
    final updates = <String, List<dynamic>>{};

    // 1. Get all entries from all tables where lastChange is later than lastSync
    for (final dao in _daos) {
      final entries = await dao.getEntriesChangedAfter(lastSync);
      final list = [];
      for(final entry in entries) {
        list.add(await dao.mapToJson(entry));
      }
      updates[dao.syncTableName] = list;
    }

    final deletionEntries = await db.deletionDao.getDeletionsAfter(lastSync);
    final deletions = deletionEntries.map((d) => d.toJson()).toList();

    final payload = {
      'userId': state.userId,
      'token': state.token,
      'lastSync': state.lastSync?.millisecondsSinceEpoch,
      'updates': updates,
      'deletions': deletions,
    };

    final baseUrl = state.url.trim().replaceAll(RegExp(r'/+$'), '');

    try {
      final data = await web.send('$baseUrl/api/sync', payload);
      // Process data if present
      if (data != null) {
        await _applyServerData(data);
      }

      final deletionIds = deletionEntries.map((d) => d.id).toList();
      if (deletionIds.isNotEmpty) {
        await db.deletionDao.deleteDeletionsByIds(deletionIds);
      }

      // Update lastSync timestamp
      await db.syncStateDao.updateLastSync(state.url, syncStartTime);
      return SyncResult(success: true, data: data);
    } catch (e) {
      if (e.toString().contains('errorNoPermission')) {
        await db.syncStateDao.clearCredentials(state.url);
      }
      return SyncResult(success: false, message: e.toString());
    }
  }

  Future<void> _applyServerData(Map<String, dynamic> data) async {
    Map<String, dynamic> updates = data['updates'] ?? {};
    List<dynamic> deletions = data['deletions'] ?? [];

    final updatesByTable = updates.map((key, value) => MapEntry(key.toLowerCase(), value as List<dynamic>));

    // Apply in the order of [getSyncableDaos], so referenced entries exist before the entries referencing them
    for (final dao in _daos) {
      final entries = updatesByTable[dao.syncTableName];

      if (entries != null) {
        for(final entryJson in entries) {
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
      final tableName = deletion['tableName']?.toString();
      final syncIdHash = deletion['syncIdHash']?.toString();
      final dao = tableName == null ? null : _daoForTable(tableName);
      if (dao == null || syncIdHash == null) {
        debugPrint('Unknown deletion: $deletion');
        continue;
      }
      await dao.silentlyDeleteEntryBySyncIdHash(syncIdHash);
    }
  }

  void dispose() {
    cancelScheduledSync();
    _updateSubscription?.cancel();
  }
}
