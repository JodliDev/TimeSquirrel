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
    return db.select(db.syncStates).get();
  }

  Stream<List<SyncState>> watchAllSyncStates() {
    return db.select(db.syncStates).watch();
  }

  Future<SyncState?> getPrimarySyncState() async {
    final list = await db.select(db.syncStates).get();
    if (list.isEmpty) return null;
    return list.first;
  }

  Stream<SyncState?> watchPrimarySyncState() {
    return (db.select(db.syncStates)..limit(1)).watchSingleOrNull();
  }

  Future<void> saveSyncState({
    required String url,
    required bool enabled,
    DateTime? lastSync,
  }) async {
    final normalizedUrl = url.trim();
    final existing = await getAllSyncStates();
    await db.transaction(() async {
      for (final state in existing) {
        if (state.url != normalizedUrl) {
          await (db.delete(db.syncStates)..where((tbl) => tbl.url.equals(state.url))).go();
        }
      }
      await db.into(db.syncStates).insertOnConflictUpdate(
        SyncStatesCompanion(
          url: Value(normalizedUrl),
          enabled: Value(enabled),
          lastSync: Value(lastSync),
        ),
      );
    });

    if (enabled) {
      syncIfEnabled();
    } else {
      cancelScheduledSync();
    }
  }

  Future<void> syncIfEnabled() async {
    try {
      final enabledStates = await (db.select(db.syncStates)
            ..where((tbl) => tbl.enabled.equals(true)))
          .get();
      if (enabledStates.isNotEmpty) {
        await sync();
      }
    } catch (e) {
      debugPrint('SyncIfEnabled error: $e');
    }
  }

  Future<void> scheduleSyncForNextMinute() async {
    try {
      final enabledStates = await (db.select(db.syncStates)
            ..where((tbl) => tbl.enabled.equals(true)))
          .get();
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
      final enabledStates = await (db.select(db.syncStates)
            ..where((tbl) => tbl.enabled.equals(true)))
          .get();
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
    final projects = await _getProjectsToSync(lastSync);
    final timeblocks = await _getTimeblocksToSync(lastSync);
    final recordings = await _getRecordingsToSync(lastSync);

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
    await (db.update(db.syncStates)..where((tbl) => tbl.url.equals(state.url))).write(
      SyncStatesCompanion(
        lastSync: Value(syncStartTime),
      ),
    );

    return SyncResult(success: true, message: message, data: data);
  }

  Future<List<Project>> _getProjectsToSync(DateTime? lastSync) async {
    if (lastSync == null) {
      return db.projectDao.getAllProjects();
    }
    return (db.select(db.projects)
          ..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync)))
        .get();
  }

  Future<List<Timeblock>> _getTimeblocksToSync(DateTime? lastSync) async {
    if (lastSync == null) {
      return db.timeblockDao.getAllTimeblocks();
    }
    return (db.select(db.timeblocks)
          ..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync)))
        .get();
  }

  Future<List<Recording>> _getRecordingsToSync(DateTime? lastSync) async {
    if (lastSync == null) {
      return db.recordingDao.getAllRecordings();
    }
    return (db.select(db.recordings)
          ..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync)))
        .get();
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
    final existing = await (db.select(db.projects)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();

    if (existing == null) {
      await db.into(db.projects).insert(
            ProjectsCompanion.insert(
              name: serverProject.name,
              color: serverProject.color,
              syncId: Value(serverProject.syncId),
              lastChange: Value(serverProject.lastChange),
            ),
          );
    } else {
      if (existing.lastChange.isBefore(serverProject.lastChange)) {
        await (db.update(db.projects)..where((tbl) => tbl.syncId.equals(syncId))).write(
              ProjectsCompanion(
                name: Value(serverProject.name),
                color: Value(serverProject.color),
                lastChange: Value(serverProject.lastChange),
              ),
            );
      }
    }
  }

  Future<void> _applyTimeblockEntry(Map<String, dynamic> json) async {
    final syncId = json['syncId']?.toString();
    if (syncId == null || syncId.isEmpty) return;

    final normalizedJson = Map<String, dynamic>.from(json);
    normalizedJson['id'] ??= 0;
    normalizedJson['title'] ??= '';

    final serverTimeblock = Timeblock.fromJson(normalizedJson, serializer: serializer);
    final existing = await (db.select(db.timeblocks)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();

    if (existing == null) {
      await db.into(db.timeblocks).insert(
            TimeblocksCompanion.insert(
              title: Value(serverTimeblock.title),
              date: serverTimeblock.date,
              startTime: serverTimeblock.startTime,
              endTime: serverTimeblock.endTime,
              recurrence: serverTimeblock.recurrence,
              color: serverTimeblock.color,
              projectId: serverTimeblock.projectId,
              syncId: Value(serverTimeblock.syncId),
              lastChange: Value(serverTimeblock.lastChange),
            ),
          );
    } else {
      if (existing.lastChange.isBefore(serverTimeblock.lastChange)) {
        await (db.update(db.timeblocks)..where((tbl) => tbl.syncId.equals(syncId))).write(
              TimeblocksCompanion(
                title: Value(serverTimeblock.title),
                date: Value(serverTimeblock.date),
                startTime: Value(serverTimeblock.startTime),
                endTime: Value(serverTimeblock.endTime),
                recurrence: Value(serverTimeblock.recurrence),
                color: Value(serverTimeblock.color),
                projectId: Value(serverTimeblock.projectId),
                lastChange: Value(serverTimeblock.lastChange),
              ),
            );
      }
    }
  }

  Future<void> _applyRecordingEntry(Map<String, dynamic> json) async {
    final syncId = json['syncId']?.toString();
    if (syncId == null || syncId.isEmpty) return;

    final normalizedJson = Map<String, dynamic>.from(json);
    normalizedJson['id'] ??= 0;
    normalizedJson['description'] ??= '';

    final serverRecording = Recording.fromJson(normalizedJson, serializer: serializer);
    final existing = await (db.select(db.recordings)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();

    if (existing == null) {
      await db.into(db.recordings).insert(
            RecordingsCompanion.insert(
              projectId: serverRecording.projectId,
              description: Value(serverRecording.description),
              date: serverRecording.date,
              startTime: serverRecording.startTime,
              endTime: Value(serverRecording.endTime),
              syncId: Value(serverRecording.syncId),
              lastChange: Value(serverRecording.lastChange),
            ),
          );
    } else {
      if (existing.lastChange.isBefore(serverRecording.lastChange)) {
        await (db.update(db.recordings)..where((tbl) => tbl.syncId.equals(syncId))).write(
              RecordingsCompanion(
                projectId: Value(serverRecording.projectId),
                description: Value(serverRecording.description),
                date: Value(serverRecording.date),
                startTime: Value(serverRecording.startTime),
                endTime: Value(serverRecording.endTime),
                lastChange: Value(serverRecording.lastChange),
              ),
            );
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
