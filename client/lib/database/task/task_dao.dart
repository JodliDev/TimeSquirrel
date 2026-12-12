import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';
import 'task_sort_order.dart';

part 'task_dao.g.dart';

@DriftAccessor(tables: [Tasks])
class TaskDao extends DatabaseAccessor<AppDatabase> with _$TaskDaoMixin, SyncableDao<Task> {
  TaskDao(super.attachedDatabase);

  /// Watches the tasks of the project with the syncIdHash [projectHashId], sorted by [Task.sortOrder].
  /// If [visibleOn] is set, only tasks without [Task.beginDate] or with a begin date on or before that day are included.
  Stream<List<Task>> watchTasksForProject(String projectHashId, {DateTime? visibleOn}) {
    final query = select(tasks)
      ..where((tbl) => tbl.projectHashId.equals(projectHashId))
      ..orderBy(_sorted);
    if (visibleOn != null) {
      query.where((tbl) => tbl.beginDate.isNull() | tbl.beginDate.isSmallerOrEqualValue(formatDate(visibleOn)));
    }
    return query.watch();
  }

  /// All tasks, sorted by [Task.sortOrder]
  Future<List<Task>> getAllTasks() {
    return (select(tasks)..orderBy(_sorted)).get();
  }

  /// Open tasks that are not team tasks and have a reminder after [after], the earliest first (see task_reminders.dart)
  Future<List<Task>> getUpcomingReminderTasks(DateTime after) {
    return (_reminderTasks()
      ..where((tbl) => tbl.reminderDate.isBiggerThanValue(after))
      ..orderBy([(tbl) => OrderingTerm.asc(tbl.reminderDate)])).get();
  }

  /// Watches the open tasks that are not team tasks and have a reminder (emits whenever their reminders may have changed)
  Stream<List<Task>> watchReminderTasks() => _reminderTasks().watch();

  SimpleSelectStatement<$TasksTable, Task> _reminderTasks() => select(tasks)
    ..where((tbl) => tbl.reminderDate.isNotNull() & tbl.isDone.equals(false) & tbl.isTeam.equals(false));

  /// Order of the tasks in a project: by [Task.sortOrder], ties by creation
  static final _sorted = [
    ($TasksTable tbl) => OrderingTerm.asc(tbl.sortOrder),
    ($TasksTable tbl) => OrderingTerm.asc(tbl.id),
  ];

  /// Moves [task] right after [after] or, if [after] is null, right before [before] (both tasks of the same project),
  /// see [moveTaskSortOrders]. Returns the tasks that changed. Nothing is written if [canEdit] returns false for one of them.
  Future<List<Task>> moveTask(Task task, {Task? after, Task? before, Future<bool> Function(Task task)? canEdit}) async {
    final projectTasks = await (select(tasks)
      ..where((tbl) => tbl.projectHashId.equals(task.projectHashId))
      ..orderBy(_sorted)).get();
    final changed = moveTaskSortOrders(projectTasks, task, after: after, before: before);
    // Checked before writing, since canEdit may show a dialog
    for (final entry in changed) {
      if (canEdit != null && !await canEdit(entry)) return const [];
    }
    await transaction(() async {
      for (final entry in changed) {
        await updateTask(entry);
      }
    });
    return changed;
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
    DateTime? dueDate,
    DateTime? reminderDate,
    int priority = 0,
    List<String> tags = const [],
    required String projectHashId,
  }) async {
    return insertTask(
      TasksCompanion.insert(
        title: title,
        description: Value(description),
        beginDate: Value(beginDate),
        dueDate: Value(dueDate),
        reminderDate: Value(reminderDate),
        priority: Value(priority),
        sortOrder: Value(newTaskSortOrder(clock.now())),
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

  /// Deletes the done tasks that were completed at or before [completedBefore] (like [deleteEntry], so the deletions
  /// are synced) and returns how many were deleted. Tasks that were completed before [Task.completeDate] existed have
  /// none, so their last change is used instead.
  /// Done tasks of team members that this user is not allowed to delete are kept (see [TeamState.canEdit]),
  /// since the server would reject their deletion.
  Future<int> deleteDoneTasks({required DateTime completedBefore}) async {
    final doneTasks = await (select(tasks)
      ..where((tbl) =>
          tbl.isDone.equals(true) &
          tbl.completeDate.isSmallerOrEqualValue(completedBefore))).get();
    if (doneTasks.isEmpty) return 0;
    final ownUserId = (await db.syncStates.getSyncState())?.userId;
    final team = await db.teamStates.getTeamState();
    final deletable = doneTasks.where((task) =>
        team.canEdit(ownUserId: ownUserId, table: tasksTable, isTeam: task.isTeam, userId: task.userId)).toList();
    await transaction(() async {
      for (final task in deletable) {
        await deleteEntry(task.id);
      }
    });
    return deletable.length;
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
