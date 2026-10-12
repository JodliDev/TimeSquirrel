import 'dart:async';
import 'dart:convert';
import 'dart:ui';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../database/database.dart';

class CustomValueSerializer extends ValueSerializer {
  static const _defaultSerializer = ValueSerializer.defaults();
  const CustomValueSerializer();

  @override
  T fromJson<T>(dynamic json) {
    if (json == null) {
      return null as T;
    }
    if (T == Color) {
      if (json is int) {
        return Color(json) as T;
      } else if (json is String) {
        return Color(int.parse(json)) as T;
      }
    }
    if (T == DateTime) {
      if (json is int) {
        if (json > 100000000000) {
          return DateTime.fromMillisecondsSinceEpoch(json) as T;
        } else {
          return DateTime.fromMillisecondsSinceEpoch(json * 1000) as T;
        }
      } else if (json is String) {
        return DateTime.parse(json) as T;
      }
    }
    return _defaultSerializer.fromJson<T>(json);
  }

  @override
  dynamic toJson<T>(T value) {
    if (value is Color) {
      // ignore: deprecated_member_use
      return value.value;
    }
    if (value is DateTime) {
      return value.millisecondsSinceEpoch ~/ 1000;
    }
    return _defaultSerializer.toJson<T>(value);
  }
}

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
      if (_isSyncing) return;
      final relevantUpdates = updates.where((u) => u.table != 'sync_states');
      if (relevantUpdates.isNotEmpty) {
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
    final lastSync = state.lastSync;

    // 1. Get all entries from all tables where lastChange is later than lastSync
    final projects = await db.projectDao.getProjectsChangedAfter(lastSync);
    final timeblocks = await db.timeblockDao.getTimeblocksChangedAfter(lastSync);
    final recordings = await db.recordingDao.getRecordingsChangedAfter(lastSync);

    final payload = <String, dynamic>{
      'projects': projects.map((e) => e.toJson(serializer: serializer)).toList(),
      'timeblocks': timeblocks.map((e) => e.toJson(serializer: serializer)).toList(),
      'recordings': recordings.map((e) => e.toJson(serializer: serializer)).toList(),
    };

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
      final entries = _extractTableEntries(entry.value);

      if (tableName == 'projects' || tableName == 'project') {
        for (final item in entries) {
          await _applyProjectEntry(item);
        }
      } else if (tableName == 'timeblocks' || tableName == 'timeblock') {
        for (final item in entries) {
          await _applyTimeblockEntry(item);
        }
      } else if (tableName == 'recordings' || tableName == 'recording') {
        for (final item in entries) {
          await _applyRecordingEntry(item);
        }
      }
    }
  }

  Future<void> _applyProjectEntry(Map<String, dynamic> json) async {
    final syncId = json['syncId']?.toString();
    if (syncId == null || syncId.isEmpty) return;

    final normalizedJson = Map<String, dynamic>.from(json);
    normalizedJson['id'] ??= 0;

    final serverProject = Project.fromJson(normalizedJson, serializer: serializer);
    await db.projectDao.upsertSyncedProject(serverProject);
  }

  Future<void> _applyTimeblockEntry(Map<String, dynamic> json) async {
    final syncId = json['syncId']?.toString();
    if (syncId == null || syncId.isEmpty) return;

    final normalizedJson = Map<String, dynamic>.from(json);
    normalizedJson['id'] ??= 0;
    normalizedJson['title'] ??= '';

    final serverTimeblock = Timeblock.fromJson(normalizedJson, serializer: serializer);
    await db.timeblockDao.upsertSyncedTimeblock(serverTimeblock);
  }

  Future<void> _applyRecordingEntry(Map<String, dynamic> json) async {
    final syncId = json['syncId']?.toString();
    if (syncId == null || syncId.isEmpty) return;

    final normalizedJson = Map<String, dynamic>.from(json);
    normalizedJson['id'] ??= 0;
    normalizedJson['description'] ??= '';

    final serverRecording = Recording.fromJson(normalizedJson, serializer: serializer);
    await db.recordingDao.upsertSyncedRecording(serverRecording);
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
