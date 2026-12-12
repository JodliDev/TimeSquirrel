import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'task_dao.g.dart';

@DriftAccessor(tables: [Tasks])
class TaskDao extends DatabaseAccessor<AppDatabase> with _$TaskDaoMixin, SyncableDao<Task> {
  TaskDao(super.attachedDatabase);

  /// Watches the tasks of the project with the syncIdHash [projectHashId].
  /// If [visibleOn] is set, only tasks without [Task.beginDate] or with a begin date on or before that day are included.
  Stream<List<Task>> watchTasksForProject(String projectHashId, {DateTime? visibleOn}) {
    final query = select(tasks)..where((tbl) => tbl.projectHashId.equals(projectHashId));
    if (visibleOn != null) {
      query.where((tbl) => tbl.beginDate.isNull() | tbl.beginDate.isSmallerOrEqualValue(formatDate(visibleOn)));
    }
    return query.watch();
  }

  Future<List<Task>> getAllTasks() {
    return select(tasks).get();
  }

  Future<int> insertTask(TasksCompanion entry) async {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    entry = entry.copyWith(isTeam: Value(await isTeamProject(entry.projectHashId.value)));
    return into(tasks).insert(entry);
  }

  Future<int> addTask({
    required String title,
    String description = '',
    DateTime? beginDate,
    int priority = 0,
    List<String> tags = const [],
    required String projectHashId,
  }) async {
    return insertTask(
      TasksCompanion.insert(
        title: title,
        description: Value(description),
        beginDate: Value(beginDate),
        priority: Value(priority),
        tags: Value(tags),
        projectHashId: projectHashId,
      ),
    );
  }

  Future<bool> updateTask(Task entry, [bool silent = false]) async {
    entry = entry.copyWith(isTeam: await isTeamProject(entry.projectHashId));
    return update(tasks).replace(silent ? entry : entry.toCompanion(false).copyWith(lastChange: Value.absent(), needsUpload: const Value(true)));
  }

  /// Marks [task] as done or not done. [Task.completeDate] is set to now when it becomes done
  /// (an already done task keeps its date) and removed when it is not done anymore.
  Future<bool> setTaskDone(Task task, bool isDone) {
    final completeDate = isDone ? (task.isDone ? task.completeDate : null) ?? clock.now() : null;
    return updateTask(task.copyWith(isDone: isDone, completeDate: Value(completeDate)));
  }

  @override
  Future<Task> getFromJson(Map<String, dynamic> map) async {
    return Task.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Task entry) async {
    return entry.toJson();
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
