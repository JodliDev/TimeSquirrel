import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'timeblock_dao.g.dart';

@DriftAccessor(tables: [Timeblocks], include: {'timeblock_sql.drift'})
class TimeblockDao extends DatabaseAccessor<AppDatabase> with _$TimeblockDaoMixin, SyncableDao<Timeblock> {
  TimeblockDao(super.attachedDatabase);

  Stream<List<Timeblock>> watchAllTimeblocks() {
    return select(timeblocks).watch();
  }

  Stream<List<Timeblock>> watchTimeblocksForDay(DateTime date) {
    return selectTimeblocksForDay(date).watch();
  }

  Future<List<Timeblock>> getAllTimeblocks() {
    return select(timeblocks).get();
  }

  Future<int> insertTimeblock(TimeblocksCompanion entry) {
    if (!entry.syncId.present || entry.syncId.value.isEmpty) {
      final syncId = calculateSyncId(entry);
      entry = entry.copyWith(syncId: Value(syncId));
    }
    return into(timeblocks).insert(entry);
  }

  Future<int> addTimeblock({
    required String title,
    required DateTime date,
    required DateTime startTime,
    required DateTime endTime,
    required String recurrence,
    required Color color,
    required int projectId,
  }) async {
    return db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: Value(title),
        date: normalizeDate(date),
        startTime: startTime,
        endTime: endTime,
        recurrence: recurrence,
        color: color,
        projectId: projectId,
      ),
    );
  }

  Future<bool> updateTimeblock(Insertable<Timeblock> entry) {
    return update(timeblocks).replace(entry);
  }

  Future<int> deleteTimeblock(int id) {
    return (delete(timeblocks)..where((tbl) => tbl.id.equals(id))).go();
  }


  @override
  UpdateCompanion<Timeblock> getCompanion(Timeblock entry) {
    return entry.toCompanion(false);
  }

  @override
  DateTime getLastChange(Timeblock entry) {
    return entry.lastChange;
  }

  @override
  String getSyncId(Timeblock entry) {
    return entry.syncId;
  }

  @override
  TableInfo<AutoIncrementingPrimaryKey, Timeblock> getTableInfo() {
    return timeblocks;
  }
}
