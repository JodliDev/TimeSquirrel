import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../providers/tasks_provider.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';

const todoBoxWidth = 300.0;

/// List of the Task entries of [projectId], followed by a button to add a new Task entry.
/// Uses the theme colors if [textColor] or [color] are null.
class TaskList extends ConsumerWidget {
  final int projectId;
  final Color? textColor;
  final Color? color;
  final double fontSize;

  const TaskList({
    super.key,
    required this.projectId,
    this.textColor,
    this.color,
    this.fontSize = 10,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tasks = ref.watch(tasksForProjectProvider(projectId)).asData?.value ?? const <Task>[];
    final rowHeight = fontSize + 8;

    Widget taskRow(Widget child) => SizedBox(
      height: rowHeight,
      child: Align(alignment: Alignment.center, child: child),
    );

    return LayoutBuilder(
      builder: (context, constraints) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Spacer(),
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: 50, maxWidth: min(todoBoxWidth, constraints.maxWidth)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final task in tasks)
                  taskRow(TaskEntryRow(
                    task: task,
                    textColor: textColor,
                    fontSize: fontSize,
                  )),
                taskRow(TaskAddButton(
                  projectId: projectId,
                  textColor: textColor ?? theme.colorScheme.onSecondaryContainer,
                  color: color ?? theme.colorScheme.secondaryContainer,
                  fontSize: fontSize,
                )),
              ],
            ),
          ),
          Spacer()
        ],
      )
    );
  }
}
