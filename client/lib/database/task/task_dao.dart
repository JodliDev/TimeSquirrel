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

  /// Watches all tasks, sorted by [Task.sortOrder]
  Stream<List<Task>> watchAllTasks() {
    return (select(tasks)..orderBy(_sorted)).watch();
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

  /// Open tasks that are not team tasks and have a reminder at or before [until] (see task_reminders.dart)
  Future<List<Task>> getPastReminderTasks(DateTime until) {
    return (_reminderTasks()..where((tbl) => tbl.reminderDate.isSmallerOrEqualValue(until))).get();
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

  /// If [entry] has no syncIdHash, it is only inserted if it does not exist yet (see [insertNewEntry])
  Future<int> insertTask(TasksCompanion entry) async {
    final isTeam = await isTeamProject(entry.projectHashId.value);
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      return insertNewEntry(entry, isTeam: isTeam);
    }
    entry = entry.copyWith(isTeam: Value(isTeam));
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

  /// Adds a task after all other tasks of the project (some may have been moved behind the current time)
  Future<Task> addTaskAtEnd({required String title, List<String> tags = const [], required String projectHashId}) {
    return transaction(() async {
      final maxSortOrder = tasks.sortOrder.max();
      final last = await (selectOnly(tasks)
        ..addColumns([maxSortOrder])
        ..where(tasks.projectHashId.equals(projectHashId))).map((row) => row.read(maxSortOrder)).getSingle();
      final now = newTaskSortOrder(clock.now());
      final id = await insertTask(TasksCompanion.insert(
        title: title,
        sortOrder: Value(last == null || last < now ? now : last + 1),
        tags: Value(tags),
        projectHashId: projectHashId,
      ));
      return _getTask(id);
    });
  }

  /// Adds an empty task with [tags] right after [after].
  /// It is added at the end if that would change a task for which [canEdit] returns false (see [moveTask])
  Future<Task> addEmptyTaskAfter(Task after, {List<String> tags = const [], required bool Function(Task task) canEdit}) {
    return transaction(() async {
      final id = await addTask(title: '', tags: tags, projectHashId: after.projectHashId);
      final task = await _getTask(id);
      await moveTask(task, after: after, canEdit: (entry) async => entry.id == id || canEdit(entry));
      return _getTask(id);
    });
  }

  Future<Task> _getTask(int id) => (select(tasks)..where((tbl) => tbl.id.equals(id))).getSingle();

  /// Only changes the title, so other changes that were made while it was entered are kept
  Future<void> updateTitle(int id, String title) {
    return (update(tasks)..where((tbl) => tbl.id.equals(id)))
        .write(TasksCompanion(title: Value(title), needsUpload: const Value(true)));
  }

  Future<void> deleteTasks(Iterable<Task> entries) {
    return transaction(() async {
      for (final entry in entries) {
        await deleteEntry(entry.id);
      }
    });
  }

  /// Saves [entry]. Its assignment is removed if it is not a team task (anymore)
  Future<bool> updateTask(Task entry, [bool silent = false]) async {
    final isTeam = await isTeamProject(entry.projectHashId);
    entry = entry.copyWith(isTeam: isTeam, assignedTo: isTeam ? Value(entry.assignedTo) : const Value(null));
    return update(tasks).replace(silent ? entry : entry.toCompanion(false).copyWith(lastChange: Value.absent(), needsUpload: const Value(true)));
  }

  /// Marks [task] as done or not done. [Task.completeDate] is set to now when it becomes done
  /// (an already done task keeps its date) and removed when it is not done anymore.
  /// Assigns the team task [task] to the team member [userId], or removes its assignment if [userId] is null
  Future<bool> assignTask(Task task, int? userId) => updateTask(task.copyWith(assignedTo: Value(userId)));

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
