import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'task_dao.g.dart';

@DriftAccessor(tables: [Tasks])
class TaskDao extends DatabaseAccessor<AppDatabase> with _$TaskDaoMixin, SyncableDao<Task> {
  TaskDao(super.attachedDatabase);

  Stream<List<Task>> watchTasksForProject(int projectId) {
    return (select(tasks)..where((tbl) => tbl.projectId.equals(projectId))).watch();
  }

  Future<List<Task>> getAllTasks() {
    return select(tasks).get();
  }

  Future<int> insertTask(TasksCompanion entry) {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    return into(tasks).insert(entry);
  }

  Future<int> addTask({required String title, String description = '', required int projectId}) async {
    return insertTask(
      TasksCompanion.insert(
        title: title,
        description: Value(description),
        projectId: projectId,
      ),
    );
  }

  Future<bool> updateTask(Task entry, [bool silent = false]) {
    return update(tasks).replace(silent ? entry : entry.toCompanion(true).copyWith(lastChange: Value.absent()));
  }

  Future<bool> setTaskDone(Task task, bool isDone) {
    return updateTask(task.copyWith(isDone: isDone));
  }

  @override
  Future<Task> getFromJson(Map<String, dynamic> map) async {
    await projectSyncIdHashToId(map);
    return Task.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Task entry) async {
    final json = entry.toJson();
    await projectIdToSyncIdHash(json);
    return json;
  }

  @override
  UpdateCompanion<Task> getCompanion(Task entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Task entry) {
    return entry.lastChange;
  }

  @override
  String getSyncIdHash(Task entry) {
    return entry.syncIdHash;
  }

  @override
  TableInfo<SyncableTable, Task> getTableInfo() {
    return tasks;
  }
}
