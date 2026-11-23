import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/tables.dart';

import 'database.dart';

mixin SyncableDao<T extends DataClass> on DatabaseAccessor<AppDatabase> {
  TableInfo<SyncableTable, T> getTableInfo();
  String getSyncIdHash(T entry);
  DateTime getLastChange(T entry);
  UpdateCompanion<T> getCompanion(T entry);
  Future<T> getFromJson(Map<String, dynamic> map);
  Future<Map<String, dynamic>> mapToJson(T entry);

  Future<List<T>> getEntriesChangedAfter(DateTime date, int limit) {
    return (
        select(getTableInfo())
          ..where((tbl) => tbl.lastChange.isBiggerThanValue(date))
          ..orderBy([(tbl) => OrderingTerm(expression: tbl.lastChange)])
          ..limit(limit)
    ).get();
  }

  Future<T?> getEntryBySyncIdHash(String syncIdHash) {
    return (select(getTableInfo())..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).getSingleOrNull();
  }

  Future<int> deleteEntry(int id) async {
    final entry = await (select(getTableInfo())..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    final count = await (delete(getTableInfo())..where((tbl) => tbl.id.equals(id))).go();
    if (entry != null) {
      final syncIdHash = getSyncIdHash(entry);
      await db.deletionDao.insertDeletion(
        table: getTableInfo().actualTableName,
        syncIdHash: syncIdHash,
        deleteDate: DateTime.now(),
      );
    }
    return count;
  }

  Future<int> silentlyDeleteEntryBySyncIdHash(String syncIdHash) async {
    return await (delete(getTableInfo())..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).go();
  }

  Future<void> upsertEntry(T entry) async {
    if (getSyncIdHash(entry).isEmpty) return;
    final existing = await getEntryBySyncIdHash(getSyncIdHash(entry));
    if (existing == null) {
      await into(getTableInfo()).insert(getCompanion(entry));
    } else if (getLastChange(existing).isBefore(getLastChange(entry))) {
      await (update(getTableInfo())..where((SyncableTable tbl) =>
          tbl.syncIdHash.equals(getSyncIdHash(entry)))).write(getCompanion(entry));
    }
  }

  Future<void> projectSyncIdHashToId(Map<String, dynamic> map) async {
    final projectSyncIdHash = map['projectId'];
    final project = await db.projectDao.getProjectBySyncIdHash(projectSyncIdHash.toString());

    map['projectId'] = project?.id ?? int.tryParse(map['projectId']) ?? -1;
  }

  Future<void> projectIdToSyncIdHash(Map<String, dynamic> map) async {
    final project = await db.projectDao.getProjectById(map['projectId'] as int);
    map['projectId'] = project!.syncIdHash;
  }
}