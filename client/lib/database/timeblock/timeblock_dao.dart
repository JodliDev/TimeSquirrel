import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../sync_helper.dart';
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
    final id = getEntryId(entry);
    return (update(timeblocks)..where((tbl) => tbl.id.equals(id)))
        .write(prepareForUpdate(entry))
        .then((rows) => rows > 0);
  }

  Future<int> deleteTimeblock(int id) {
    return (delete(timeblocks)..where((tbl) => tbl.id.equals(id))).go();
  }
}
