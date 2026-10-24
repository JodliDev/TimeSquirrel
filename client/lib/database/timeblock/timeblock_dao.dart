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

  Future<Timeblock?> getTimeblock(int id) {
    return (select(timeblocks)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<int> insertTimeblock(TimeblocksCompanion entry) {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    return into(timeblocks).insert(entry);
  }

  Future<int> addTimeblock({
    required String title,
    required DateTime date,
    required DateTime startTime,
    required DateTime endTime,
    required String recurrence,
    DateTime? endRecurrence,
    required Color color,
    required int projectId,
    String? overrideFor,
    bool overrideDeletion = false,
  }) async {
    return insertTimeblock(
      TimeblocksCompanion.insert(
        title: Value(title),
        date: normalizeDate(date),
        startTime: startTime,
        endTime: endTime,
        recurrence: recurrence,
        endRecurrence: Value(endRecurrence == null ? null : normalizeDate(endRecurrence)),
        color: color,
        projectId: projectId,
        overrideFor: Value(overrideFor),
        overrideDeletion: Value(overrideDeletion),
      ),
    );
  }

  Future<bool> updateTimeblock(Insertable<Timeblock> entry) {
    return update(timeblocks).replace(entry);
  }

  @override
  Future<int> deleteEntry(int id) async {
    final entry = await getTimeblock(id);
    if (entry == null) {
      return 0;
    }

    final overrides = await (select(timeblocks)
      ..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash))
    ).get();
    for (final override in overrides) {
      await db.timeblockToDoDao.deleteLinksForOwner(override.id);
    }
    await db.timeblockToDoDao.deleteLinksForOwner(id);

    final count = await (delete(timeblocks)
      ..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash))
    ).go();
    return await super.deleteEntry(id) + count;
  }

  @override
  Map<String, SyncableDao> get syncReferences => {'projectId': db.projectDao};

  @override
  Future<Timeblock> getFromJson(Map<String, dynamic> map) async {
    await syncIdHashesToIds(map);
    return Timeblock.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Timeblock entry) async {
    final json = entry.toJson();
    await idsToSyncIdHashes(json);
    return json;
  }

  @override
  UpdateCompanion<Timeblock> getCompanion(Timeblock entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Timeblock entry) {
    return entry.lastChange;
  }

  @override
  String getSyncIdHash(Timeblock entry) {
    return entry.syncIdHash;
  }

  @override
  String get syncTableName => 'timeblock';

  @override
  TableInfo<SyncableTable, Timeblock> getTableInfo() {
    return timeblocks;
  }
}
