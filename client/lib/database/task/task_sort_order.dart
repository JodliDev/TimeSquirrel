import '../database.dart';

/// 2001-01-01T00:00:00Z, the reference date of Apple
final _appleEpoch = DateTime.utc(2001);

/// Distance to the neighbor when a task is moved to the start or the end of a project
const _sortOrderGap = 1024;

/// [Task.sortOrder] of a task created at [time]: the seconds since 2001-01-01, like Apple Reminders does,
/// so new tasks are sorted after older ones (must match `newTaskSortOrder()` of the server)
int newTaskSortOrder(DateTime time) => time.difference(_appleEpoch).inSeconds;

/// Returns the tasks of [projectTasks] (all tasks of the project, sorted by [Task.sortOrder] and id)
/// whose [Task.sortOrder] changes when [task] is moved right after [after] or, if [after] is null, right before [before].
///
/// [task] gets a sort order between its new neighbors. If there is no space between them, the tasks after it are
/// pushed back as far as needed (which only changes as few tasks as possible).
/// Returns nothing if neither [after] nor [before] is a task of [projectTasks].
List<Task> moveTaskSortOrders(List<Task> projectTasks, Task task, {Task? after, Task? before}) {
  final list = projectTasks.where((t) => t.id != task.id).toList();
  final afterIndex = after == null ? -1 : list.indexWhere((t) => t.id == after.id);
  final beforeIndex = before == null ? -1 : list.indexWhere((t) => t.id == before.id);
  final index = afterIndex != -1 ? afterIndex + 1 : beforeIndex;
  if (index == -1) return const [];
  list.insert(index, task);

  final orders = [for (final t in list) t.sortOrder];
  final previous = index > 0 ? orders[index - 1] : null;
  final next = index < orders.length - 1 ? orders[index + 1] : null;
  orders[index] = switch ((previous, next)) {
    (null, null) => task.sortOrder,
    (null, final int next) => next - _sortOrderGap,
    (final int previous, null) => previous + _sortOrderGap,
    (final int previous, final int next) when next - previous >= 2 => previous + (next - previous) ~/ 2,
    (final int previous, _) => previous + 1,
  };
  for (var i = index + 1; i < orders.length && orders[i] <= orders[i - 1]; i++) {
    orders[i] = orders[i - 1] + 1;
  }
  return [
    for (var i = index; i < list.length; i++)
      if (orders[i] != list[i].sortOrder) list[i].copyWith(sortOrder: orders[i]),
  ];
}
