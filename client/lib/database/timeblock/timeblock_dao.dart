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
    required String? description,
    required DateTime date,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required String recurrence,
    DateTime? endRecurrence,
    required int projectId,
    String? overrideFor,
    bool overrideDeletion = false,
  }) async {
    return insertTimeblock(
      TimeblocksCompanion.insert(
        description: Value(description),
        date: normalizeDate(date),
        startTime: startTime,
        endTime: endTime,
        recurrence: recurrence,
        endRecurrence: Value(endRecurrence == null ? null : normalizeDate(endRecurrence)),
        projectId: projectId,
        overrideFor: Value(overrideFor),
        overrideDeletion: Value(overrideDeletion),
      ),
    );
  }

  Future<bool> updateTimeblock(Insertable<Timeblock> entry) {
    return update(timeblocks).replace(entry);
  }

  /// Deletes the timeblock [id] together with its overrides.
  /// Every deleted entry gets a deletion record, so other devices and the server delete the overrides as well.
  @override
  Future<int> deleteEntry(int id) {
    return transaction(() async {
      final entry = await getTimeblock(id);
      if (entry == null) {
        return 0;
      }

      final overrides = await (select(timeblocks)..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash))).get();
      var count = 0;
      for (final override in overrides) {
        count += await super.deleteEntry(override.id);
      }
      return count + await super.deleteEntry(id);
    });
  }

  @override
  Future<Timeblock> getFromJson(Map<String, dynamic> map) async {
    await projectSyncIdHashToId(map);
    return Timeblock.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Timeblock entry) async {
    final json = entry.toJson();
    await projectIdToSyncIdHash(json);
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
  TableInfo<SyncableTable, Timeblock> getTableInfo() {
    return timeblocks;
  }
}
