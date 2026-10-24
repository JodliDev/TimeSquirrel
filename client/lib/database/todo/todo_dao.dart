import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'todo_dao.g.dart';

@DriftAccessor(tables: [ToDos])
class ToDoDao extends DatabaseAccessor<AppDatabase> with _$ToDoDaoMixin, SyncableDao<ToDo> {
  ToDoDao(super.attachedDatabase);

  Future<List<ToDo>> getAllToDos() {
    return select(toDos).get();
  }

  Future<ToDo?> getToDo(int id) {
    return (select(toDos)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<int> insertToDo(ToDosCompanion entry) {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    return into(toDos).insert(entry);
  }

  Future<int> addToDo({required String title, String description = ''}) {
    return insertToDo(
      ToDosCompanion.insert(
        title: title,
        description: Value(description),
        // Included in the syncIdHash, so ToDos with the same title do not collide
        lastChange: Value(DateTime.now()),
      ),
    );
  }

  Future<bool> updateToDo(Insertable<ToDo> entry) {
    return update(toDos).replace(entry);
  }

  Future<bool> setDone(ToDo entry, bool isDone) {
    return updateToDo(entry.copyWith(isDone: isDone));
  }

  @override
  Future<int> deleteEntry(int id) async {
    await db.recordingToDoDao.deleteLinksForToDo(id);
    await db.timeblockToDoDao.deleteLinksForToDo(id);
    return super.deleteEntry(id);
  }

  @override
  Future<ToDo> getFromJson(Map<String, dynamic> map) async {
    return ToDo.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(ToDo entry) async {
    return entry.toJson();
  }

  @override
  UpdateCompanion<ToDo> getCompanion(ToDo entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(ToDo entry) {
    return entry.lastChange;
  }

  @override
  String getSyncIdHash(ToDo entry) {
    return entry.syncIdHash;
  }

  @override
  String get syncTableName => 'todo';

  @override
  TableInfo<SyncableTable, ToDo> getTableInfo() {
    return toDos;
  }
}
