import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'recording_dao.g.dart';

@DriftAccessor(tables: [Recordings], include: {'recording_sql.drift'})
class RecordingDao extends DatabaseAccessor<AppDatabase> with _$RecordingDaoMixin, SyncableDao<Recording> {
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

  @override
  Future<Recording> getFromJson(Map<String, dynamic> map) async {
    await projectSyncIdToId(map);
    return Recording.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Recording entry) async {
    final json = entry.toJson();
    json['projectId'] = (await db.projectDao.getProjectById(entry.id))!.syncId;
    return json;
  }

  @override
  UpdateCompanion<Recording> getCompanion(Recording entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Recording entry) {
    return entry.lastChange;
  }

  @override
  String getSyncId(Recording entry) {
    return entry.syncId;
  }

  @override
  TableInfo<AutoIncrementingPrimaryKey, Recording> getTableInfo() {
    return recordings;
  }
}
