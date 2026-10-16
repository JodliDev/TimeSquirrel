import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/tables.dart';

import 'database.dart';

mixin SyncableDao<T extends DataClass> on DatabaseAccessor<AppDatabase> {
  TableInfo<AutoIncrementingPrimaryKey, T> getTableInfo();
  String getSyncId(T entry);
  DateTime getLastChange(T entry);
  UpdateCompanion<T> getCompanion(T entry);
  Future<T> getFromJson(Map<String, dynamic> map);
  Future<Map<String, dynamic>> mapToJson(T entry);

  Future<List<T>> getEntriesChangedAfter(DateTime date) {
    return (select(getTableInfo())..where((tbl) => tbl.lastChange.isBiggerThanValue(date))).get();
  }

  Future<T?> getEntryBySyncId(String syncId) {
    return (select(getTableInfo())..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<void> upsertEntry(T entry) async {
    if (getSyncId(entry).isEmpty) return;
    final existing = await getEntryBySyncId(getSyncId(entry));
    if (existing == null) {
      await into(getTableInfo()).insert(getCompanion(entry));
    } else if (getLastChange(existing).isBefore(getLastChange(entry))) {
      await (update(getTableInfo())..where((AutoIncrementingPrimaryKey tbl) =>
          tbl.syncId.equals(getSyncId(entry)))).write(getCompanion(entry));
    }
  }

  Future<void> projectSyncIdToId(Map<String, dynamic> map) async {
    final projectSyncId = map['projectId'];
    final project = await db.projectDao.getProjectBySyncId(projectSyncId.toString());

    map['projectId'] = project?.id ?? int.tryParse(map['projectId']) ?? -1;
  }
}