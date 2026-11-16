import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../providers/tasks_provider.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';

/// List of the Task entries of [projectId], followed by a button to add a new Task entry.
/// Uses the theme colors if [textColor] or [color] are null.
class TaskList extends ConsumerWidget {
  final int projectId;
  final double fontSize;

  const TaskList({
    super.key,
    required this.projectId,
    this.fontSize = 10,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksForProjectProvider(projectId)).asData?.value ?? const <Task>[];

    Widget taskRow(Widget child) => SizedBox(
      child: Align(alignment: Alignment.center, child: child),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final task in tasks)
          taskRow(TaskEntryRow(
            task: task,
          )),
        taskRow(TaskAddButton(
          projectId: projectId,
        )),
      ],
    );
  }
}
