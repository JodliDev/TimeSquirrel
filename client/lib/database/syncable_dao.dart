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

  Future<List<T>> getEntriesChangedAfter(DateTime date) {
    return (
        select(getTableInfo())
          ..where((tbl) => tbl.lastChange.isBiggerThanValue(date))
          ..orderBy([(tbl) => OrderingTerm(expression: tbl.lastChange)])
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

  /// Deletes the entry without creating a [Deletion]. If [onlyTeam] is true, entries that are not team entries are kept.
  Future<int> silentlyDeleteEntryBySyncIdHash(String syncIdHash, {bool onlyTeam = false}) async {
    return await (delete(getTableInfo())
          ..where((tbl) => tbl.syncIdHash.equals(syncIdHash))
          ..where((tbl) => onlyTeam ? tbl.isTeam.equals(true) : const Constant(true)))
        .go();
  }

  /// Deletes the team entries of other members than [ownUserId] without creating [Deletion]s
  /// (e.g. after the permission to read them was removed)
  Future<int> silentlyDeleteTeamEntriesOfOthers(int? ownUserId) {
    return (delete(getTableInfo())
          ..where((tbl) => tbl.isTeam.equals(true) & tbl.userId.isNotNull())
          ..where((tbl) => ownUserId == null ? const Constant(true) : tbl.userId.equals(ownUserId).not()))
        .go();
  }

  /// Inserts [entry] or updates the existing entry if [entry] is newer. If [overwrite] is true, the existing entry is
  /// always replaced (e.g. to restore an entry that the user is not allowed to change).
  Future<void> upsertEntry(T entry, {bool overwrite = false}) async {
    if (getSyncIdHash(entry).isEmpty) return;
    final existing = await getEntryBySyncIdHash(getSyncIdHash(entry));
    if (existing == null) {
      await into(getTableInfo()).insert(getCompanion(entry));
    } else if (overwrite || getLastChange(existing).isBefore(getLastChange(entry))) {
      await (update(getTableInfo())..where((SyncableTable tbl) =>
          tbl.syncIdHash.equals(getSyncIdHash(entry)))).write(getCompanion(entry));
    }
  }

  /// Whether the entries of [projectId] are team entries (see [SyncableTable.isTeam])
  Future<bool> isTeamProject(int projectId) async => (await db.projectDao.getProjectById(projectId))?.isTeam ?? false;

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