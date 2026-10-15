import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../database/database.dart';
import '../database/syncable_dao.dart';

final tablesToSync = <String, SyncableDao Function(AppDatabase db)>{
  'project': (AppDatabase db) {return db.projectDao;},
  'timeblock': (AppDatabase db) {return db.timeblockDao;},
  'recording': (AppDatabase db) {return db.recordingDao;},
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

  @override
  String toString() => 'SyncResult(success: $success, message: $message)';
}

class SyncService {
  final AppDatabase db;
  final http.Client client;
  final ValueSerializer serializer;
  Timer? _scheduledTimer;
  StreamSubscription? _updateSubscription;
  bool _isSyncing = false;

  SyncService({
    required this.db,
    http.Client? client,
    ValueSerializer? serializer,
    bool autoInit = true,
  })  : client = client ?? http.Client(),
        serializer = serializer ?? const CustomValueSerializer() {
    driftRuntimeOptions.defaultSerializer = this.serializer;
    if (autoInit) {
      _init();
    }
  }

  bool get isSyncing => _isSyncing;
  bool get isScheduled => _scheduledTimer != null && _scheduledTimer!.isActive;

  void _init() {
    // 1. When server sync is enabled, the app should start syncing every time it is opened.
    syncIfEnabled();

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

  Stream<List<SyncState>> watchAllSyncStates() {
    return db.syncStateDao.watchAllSyncStates();
  }

  Future<SyncState?> getPrimarySyncState() async {
    return db.syncStateDao.getPrimarySyncState();
  }

  Stream<SyncState?> watchPrimarySyncState() {
    return db.syncStateDao.watchPrimarySyncState();
  }

  Future<void> saveSyncState({
    required String url,
    required bool enabled,
    DateTime? lastSync,
  }) async {
    await db.syncStateDao.savePrimarySyncState(
      url: url,
      enabled: enabled,
      lastSync: lastSync,
    );

    if (enabled) {
      syncIfEnabled();
    } else {
      cancelScheduledSync();
    }
  }

  Future<void> syncIfEnabled() async {
    try {
      final enabledStates = await db.syncStateDao.getEnabledSyncStates();
      if (enabledStates.isNotEmpty) {
        await sync();
      }
    } catch (e) {
      debugPrint('SyncIfEnabled error: $e');
    }
  }

  Future<void> scheduleSyncForNextMinute() async {
    try {
      final enabledStates = await db.syncStateDao.getEnabledSyncStates();
      if (enabledStates.isEmpty) return;

      if (_scheduledTimer != null && _scheduledTimer!.isActive) {
        return;
      }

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
      return const SyncResult(success: false, message: 'Sync already in progress');
    }
    _isSyncing = true;
    try {
      final enabledStates = await db.syncStateDao.getEnabledSyncStates();
      if (enabledStates.isEmpty) {
        return const SyncResult(success: true, message: 'No enabled sync servers');
      }

      SyncResult? lastResult;
      for (final state in enabledStates) {
        if (state.url.trim().isEmpty) continue;
        final result = await _syncSingleServer(state);
        if (!result.success) {
          return result;
        }
        lastResult = result;
      }
      return lastResult ?? const SyncResult(success: true);
    } catch (e) {
      debugPrint('Sync exception: $e');
      return SyncResult(success: false, message: e.toString());
    } finally {
      _isSyncing = false;
    }
  }

  Future<SyncResult> _syncSingleServer(SyncState state) async {
    final syncStartTime = DateTime.now();
    final lastSync = state.lastSync ?? DateTime(1970);
    final payload = <String, List<dynamic>>{};

    // 1. Get all entries from all tables where lastChange is later than lastSync
    for (final table in tablesToSync.keys) {
      final getDao = tablesToSync[table]!;
      final entries = await getDao(db).getEntriesChangedAfter(lastSync);
      payload[table] = entries.map((entry) => entry.toJson()).toList();
    }

    final baseUrl = state.url.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$baseUrl/api/sync');

    final http.Response response;
    try {
      response = await client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );
    } catch (e) {
      return SyncResult(success: false, message: 'Network error: $e');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return SyncResult(
        success: false,
        message: 'Server responded with status ${response.statusCode}: ${response.body}',
      );
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (e) {
      return SyncResult(success: false, message: 'Invalid JSON response: $e');
    }

    if (decoded is! Map<String, dynamic>) {
      return const SyncResult(success: false, message: 'Response format is not a JSON object');
    }

    final success = decoded['success'] == true;
    final message = decoded['message'] as String?;
    final data = decoded['data'];

    if (!success) {
      return SyncResult(
        success: false,
        message: message ?? 'Sync failed on server',
        data: data,
      );
    }

    // Process data if present
    if (data != null && data is Map) {
      await _applyServerData(Map<String, dynamic>.from(data));
    }

    // Update lastSync timestamp
    await db.syncStateDao.updateLastSync(state.url, syncStartTime);

    return SyncResult(success: true, message: message, data: data);
  }

  List<Map<String, dynamic>> _extractTableEntries(dynamic tableData) {
    if (tableData == null) return [];
    if (tableData is List) {
      return tableData.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (tableData is Map) {
      final values = tableData.values.toList();
      if (values.isNotEmpty && values.every((v) => v is Map)) {
        return values.map((v) => Map<String, dynamic>.from(v as Map)).toList();
      } else {
        return [Map<String, dynamic>.from(tableData)];
      }
    }
    return [];
  }

  Future<void> _applyServerData(Map<String, dynamic> data) async {
    for (final entry in data.entries) {
      final tableName = entry.key.toLowerCase();
      final entries = entry.value as List<dynamic>;

      if (tablesToSync.containsKey(tableName)) {
        final getDao = tablesToSync[tableName]!;
        for(final entry in entries) {
          await getDao(db).upsertEntry(entry);
        }
      }
    }
  }

  void dispose() {
    cancelScheduledSync();
    _updateSubscription?.cancel();
  }
}

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(AppDatabase.provider);
  final service = SyncService(db: db);
  ref.onDispose(service.dispose);
  return service;
});
