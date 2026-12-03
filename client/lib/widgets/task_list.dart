import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../methods.dart';
import '../providers/tasks_provider.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';

/// List of the Task entries of [projectId], followed by a button to add a new Task entry.
/// If [visibleOn] is set, only tasks that have begun on that day are shown (see [Task.beginDate]).
/// Otherwise all tasks are shown, and tasks that have not begun yet show their begin date.
class TaskList extends ConsumerWidget {
  final int projectId;
  final double fontSize;
  final DateTime? visibleOn;

  const TaskList({
    super.key,
    required this.projectId,
    this.fontSize = 10,
    this.visibleOn,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = visibleOn;
    final provider = day == null
        ? tasksForProjectProvider(projectId)
        : visibleTasksForProjectProvider((projectId: projectId, day: normalizeDate(day)));
    final tasks = ref.watch(provider).asData?.value ?? const <Task>[];

    Widget taskRow(Widget child) => SizedBox(
      child: Align(alignment: Alignment.center, child: child),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final task in tasks)
          taskRow(TaskEntryRow(
            task: task,
            showBeginDate: day == null,
          )),
        taskRow(TaskAddButton(
          projectId: projectId,
        )),
      ],
    );
  }
}
