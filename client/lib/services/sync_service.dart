import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import '../database/database.dart';
import '../database/syncable_dao.dart';

final tablesToSync = <String, SyncableDao Function(AppDatabase db)>{
  'projects': (AppDatabase db) {return db.projectDao;},
  'timeblocks': (AppDatabase db) {return db.timeblockDao;},
  'recordings': (AppDatabase db) {return db.recordingDao;},
  'tasks': (AppDatabase db) {return db.taskDao;},
};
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

/// Removes surrounding whitespace and trailing slashes of [url]
String cleanServerUrl(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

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
  bool get isScheduled => _scheduledTimer != null && _scheduledTimer!.isActive;

  void _init() {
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
    final cleanUrl = cleanServerUrl(serverUrl);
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

  Future<dynamic> _sendAuthenticated(SyncState state, String path, [Map<String, dynamic> body = const {}]) {
    return web.send('${cleanServerUrl(state.url)}$path', {
      'userId': state.userId,
      'token': state.token,
      ...body,
    });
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
    for (final table in tablesToSync.keys) {
      final getDao = tablesToSync[table]!;
      final dao = getDao(db);
      final entries = await dao.getEntriesChangedAfter(lastSync);
      final list = [];
      for(final entry in entries) {
        list.add(await dao.mapToJson(entry));
      }
      updates[table] = list;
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

    final baseUrl = cleanServerUrl(state.url);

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
      getDao(db).silentlyDeleteEntryBySyncIdHash(syncIdHash);
    }

    // Other devices may have sent open recordings from previous days
    await db.recordingDao.splitOpenRecordingsSpanningMidnight();
  }

  void dispose() {
    cancelScheduledSync();
    _updateSubscription?.cancel();
  }
}
