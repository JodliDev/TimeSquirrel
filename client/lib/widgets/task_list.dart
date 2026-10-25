import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../providers/tasks_provider.dart';
import 'task_add_button.dart';
import 'task_dropdown_button.dart';
import 'task_entry_row.dart';

const todoBoxWidth = 300.0;

/// List of the Task entries of [projectId], followed by a button to add a new Task entry.
/// If [maxRows] is set and not all tasks fit, the remaining tasks are moved into a [TaskDropdownButton].
/// Uses the theme colors if [textColor] or [color] are null.
class TaskList extends ConsumerWidget {
  final int projectId;
  final Color? textColor;
  final Color? color;
  final double fontSize;
  final int? maxRows;
  final bool showButtonLabels;

  const TaskList({
    super.key,
    required this.projectId,
    this.textColor,
    this.color,
    this.fontSize = 10,
    this.maxRows,
    this.showButtonLabels = true,
  });

  /// Height of a single row in the list for a given [fontSize].
  static double rowHeightFor(double fontSize) => fontSize + 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tasks = ref.watch(tasksForProjectProvider(projectId)).asData?.value ?? const <Task>[];
    final buttonTextColor = textColor ?? theme.colorScheme.onSecondaryContainer;
    final buttonColor = color ?? theme.colorScheme.secondaryContainer;
    final rowHeight = rowHeightFor(fontSize);

    // Rows: the tasks, followed by an "Add Task" button.
    // If not everything fits, the last available task row becomes a "Show X more" button.
    final availableRows = maxRows ?? tasks.length + 1;
    final fitsAll = availableRows >= tasks.length + 1;
    final visibleTaskCount = fitsAll ? tasks.length : max(0, availableRows - 2);
    final hiddenTasks = tasks.sublist(visibleTaskCount);
    final showButtons = availableRows > 1 || (maxRows == null && tasks.isEmpty);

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
                for (final task in tasks.take(visibleTaskCount))
                  taskRow(TaskEntryRow(
                    task: task,
                    textColor: textColor,
                    fontSize: fontSize,
                  )),
                if (!fitsAll && showButtons) ...[
                  taskRow(TaskDropdownButton(
                    projectId: projectId,
                    tasks: hiddenTasks,
                    textColor: buttonTextColor,
                    color: buttonColor,
                    fontSize: fontSize,
                    showLabel: showButtonLabels,
                  )),
                  SizedBox(height: 1,),
                ],
                if (showButtons)
                  taskRow(TaskAddButton(
                    projectId: projectId,
                    textColor: buttonTextColor,
                    color: buttonColor,
                    fontSize: fontSize,
                    showLabel: showButtonLabels,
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
