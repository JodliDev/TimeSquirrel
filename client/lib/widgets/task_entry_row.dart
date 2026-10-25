import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/tasks_provider.dart';
import 'task_dialog.dart';

/// A single Task entry with a checkmark to toggle [Task.isDone] and a delete button.
/// Tapping the title opens [TaskDialog] to edit the task.
/// Uses the theme colors if [textColor] is null.
class TaskEntryRow extends ConsumerWidget {
  final Task task;
  final double fontSize;
  final Color? textColor;
  final bool showDescription;

  const TaskEntryRow({
    super.key,
    required this.task,
    this.fontSize = 10,
    this.textColor,
    this.showDescription = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final textColor = this.textColor ?? theme.colorScheme.onSurface;
    final iconSize = fontSize + 4;

    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => getTaskDb(ref).setTaskDone(task, !task.isDone),
          child: Icon(
            task.isDone ? Icons.check_box : Icons.check_box_outline_blank,
            size: iconSize,
            color: textColor,
          ),
        ),
        SizedBox(width: fontSize / 3),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => TaskDialog.show(context, projectId: task.projectId, initialTask: task),
                child: Text(
                  task.title,
                  style: TextStyle(
                    fontSize: fontSize,
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                    color: task.isDone ? textColor.withValues(alpha: 0.6) : textColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              if (showDescription && task.description.isNotEmpty)
                Text(
                  task.description,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 2,
                ),
            ],
          ),
        ),
        Tooltip(
          message: l10n.delete,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => getTaskDb(ref).deleteEntry(task.id),
            child: Icon(Icons.delete_outline, size: iconSize, color: this.textColor ?? Colors.red),
          ),
        ),
      ],
    );
  }
}