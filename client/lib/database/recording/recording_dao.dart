import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../tables.dart';

part 'recording_dao.g.dart';

@DriftAccessor(tables: [Recordings], include: {'recording_sql.drift'})
class RecordingDao extends DatabaseAccessor<AppDatabase> with _$RecordingDaoMixin {
  RecordingDao(super.attachedDatabase);

  Stream<List<Recording>> watchAllRecordings() {
    return select(recordings).watch();
  }
  Stream<List<Recording>> watchRecordingsForDay(DateTime date) {
    return selectRecordingsForDay(date).watch();
  }

  Future<List<Recording>> getAllRecordings() {
    return select(recordings).get();
  }

  Future<Recording?> getRecordingBySyncId(String syncId) {
    return (select(recordings)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<List<Recording>> getRecordingsChangedAfter(DateTime? lastSync) {
    if (lastSync == null) {
      return getAllRecordings();
    }
    return (select(recordings)..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync))).get();
  }

  Future<int> insertRecording(RecordingsCompanion entry) {
    if (!entry.syncId.present || entry.syncId.value.isEmpty) {
      final syncId = calculateSyncId(entry);
      entry = entry.copyWith(syncId: Value(syncId));
    }
    return into(recordings).insert(entry);
  }

  Future<bool> updateRecording(Insertable<Recording> entry) {
    return update(recordings).replace(entry);
  }

  Future<int> deleteRecording(int id) {
    return (delete(recordings)..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<int> startRecording({required int projectId, String description = '', DateTime? now}) async {
    final current = now ?? DateTime.now();
    return insertRecording(
      RecordingsCompanion.insert(
        projectId: projectId,
        description: Value(description),
        date: normalizeDate(current),
        startTime: current,
        endTime: const Value(null),
      ),
    );
  }

  Future<bool> stopRecording(Recording recording, [DateTime? stopTime]) async {
    final current = stopTime ?? DateTime.now();
    final updated = recording.copyWith(
      endTime: Value(current),
    );
    return updateRecording(updated);
  }

  Future<void> upsertSyncedRecording(Recording serverRecording) async {
    if (serverRecording.syncId.isEmpty) return;
    final existing = await getRecordingBySyncId(serverRecording.syncId);
    if (existing == null) {
      await into(recordings).insert(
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
    } else if (existing.lastChange.isBefore(serverRecording.lastChange)) {
      await (update(recordings)..where((tbl) => tbl.syncId.equals(serverRecording.syncId))).write(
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
