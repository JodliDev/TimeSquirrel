import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../tables.dart';

part 'timeblock_dao.g.dart';

@DriftAccessor(tables: [Timeblocks], include: {'timeblock_sql.drift'})
class TimeblockDao extends DatabaseAccessor<AppDatabase> with _$TimeblockDaoMixin {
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

  Future<Timeblock?> getTimeblockBySyncId(String syncId) {
    return (select(timeblocks)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<List<Timeblock>> getTimeblocksChangedAfter(DateTime? lastSync) {
    if (lastSync == null) {
      return getAllTimeblocks();
    }
    return (select(timeblocks)..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync))).get();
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

  Future<void> upsertSyncedTimeblock(Timeblock serverTimeblock) async {
    if (serverTimeblock.syncId.isEmpty) return;
    final existing = await getTimeblockBySyncId(serverTimeblock.syncId);
    if (existing == null) {
      await into(timeblocks).insert(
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
    } else if (existing.lastChange.isBefore(serverTimeblock.lastChange)) {
      await (update(timeblocks)..where((tbl) => tbl.syncId.equals(serverTimeblock.syncId))).write(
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
