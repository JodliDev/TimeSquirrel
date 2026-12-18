import '../database.dart';

/// Which tasks a [TaskFilter] lets through, by [Task.isDone]
enum TaskStatusFilter { all, open, completed }

/// Filters tasks by text, done state and assigned team member (see TasksScreen)
class TaskFilter {
  /// Tasks whose title or description contains this text (case insensitive, like `%search%` in SQL)
  final String search;
  final TaskStatusFilter status;

  /// Only tasks that are assigned to this user (see [Task.assignedTo]), null for all tasks
  final int? assignedTo;

  const TaskFilter({this.search = '', this.status = TaskStatusFilter.all, this.assignedTo});

  /// Whether all tasks are let through
  bool get isEmpty => search.trim().isEmpty && status == TaskStatusFilter.all && assignedTo == null;

  bool matches(Task task) {
    final query = search.trim().toLowerCase();
    if (query.isNotEmpty && !task.title.toLowerCase().contains(query) && !task.description.toLowerCase().contains(query)) {
      return false;
    }
    final statusMatches = switch (status) {
      TaskStatusFilter.all => true,
      TaskStatusFilter.open => !task.isDone,
      TaskStatusFilter.completed => task.isDone,
    };
    return statusMatches && (assignedTo == null || task.assignedTo == assignedTo);
  }

  TaskFilter copyWith({String? search, TaskStatusFilter? status, int? Function()? assignedTo}) => TaskFilter(
        search: search ?? this.search,
        status: status ?? this.status,
        assignedTo: assignedTo == null ? this.assignedTo : assignedTo(),
      );

  @override
  bool operator ==(Object other) =>
      other is TaskFilter && search == other.search && status == other.status && assignedTo == other.assignedTo;

  @override
  int get hashCode => Object.hash(search, status, assignedTo);
}
