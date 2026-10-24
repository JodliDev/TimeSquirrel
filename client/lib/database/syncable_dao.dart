import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/tables.dart';

import 'database.dart';

mixin SyncableDao<T extends DataClass> on DatabaseAccessor<AppDatabase> {
  TableInfo<SyncableTable, T> getTableInfo();
  /// Name of this table when communicating with the sync server
  String get syncTableName;
  String getSyncIdHash(T entry);
  DateTime getLastChange(T entry);
  UpdateCompanion<T> getCompanion(T entry);
  Future<T> getFromJson(Map<String, dynamic> map);
  Future<Map<String, dynamic>> mapToJson(T entry);

  Future<List<T>> getEntriesChangedAfter(DateTime date) {
    return (select(getTableInfo())..where((tbl) => tbl.lastChange.isBiggerThanValue(date))).get();
  }

  Future<T?> getEntryBySyncIdHash(String syncIdHash) {
    return (select(getTableInfo())..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).getSingleOrNull();
  }

  Future<int> deleteEntry(int id) async {
    createDeletionEntry(id);
    return await (delete(getTableInfo())..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<void> createDeletionEntry(int id) async {
    final entry = await (select(getTableInfo())..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    if (entry != null) {
      await db.deletionDao.insertDeletion(
        table: syncTableName,
        syncIdHash: getSyncIdHash(entry),
        deleteDate: DateTime.now(),
      );
    }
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

  /// Foreign key columns (by their json key) of this table mapped to the dao of the referenced table.
  /// Local ids are not stable across devices, so these are replaced by the syncIdHash of the referenced entry for syncing.
  Map<String, SyncableDao> get syncReferences => const {};

  Future<String?> getSyncIdHashById(int id) async {
    final table = getTableInfo();
    final columns = table.asDslTable;
    final row = await (selectOnly(table)
      ..addColumns([columns.syncIdHash])
      ..where(columns.id.equals(id))
    ).getSingleOrNull();
    return row?.read(columns.syncIdHash);
  }

  Future<int?> getIdBySyncIdHash(String syncIdHash) async {
    final table = getTableInfo();
    final columns = table.asDslTable;
    final row = await (selectOnly(table)
      ..addColumns([columns.id])
      ..where(columns.syncIdHash.equals(syncIdHash))
    ).getSingleOrNull();
    return row?.read(columns.id);
  }

  /// Replaces the local ids of all [syncReferences] in [json] with the syncIdHash of the referenced entry.
  Future<void> idsToSyncIdHashes(Map<String, dynamic> json) async {
    for (final MapEntry(key: column, value: dao) in syncReferences.entries) {
      final id = json[column] as int;
      json[column] = await dao.getSyncIdHashById(id) ?? id.toString();
    }
  }

  /// Replaces the syncIdHashes of all [syncReferences] in [json] with the local id of the referenced entry.
  Future<void> syncIdHashesToIds(Map<String, dynamic> json) async {
    for (final MapEntry(key: column, value: dao) in syncReferences.entries) {
      final syncIdHash = json[column].toString();
      json[column] = await dao.getIdBySyncIdHash(syncIdHash) ?? int.tryParse(syncIdHash) ?? -1;
    }
  }
}
