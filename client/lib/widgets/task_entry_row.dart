import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/tasks_provider.dart';
import '../database/task/task_priority.dart';
import 'task_dialog.dart';
import 'team_permission.dart';

/// A single Task entry with a checkmark to toggle [Task.isDone], a flag of its priority (if it has one) and a delete button.
/// Tapping the title opens [TaskDialog] to edit the task.
/// If [showBeginDate] is true and the task has not begun yet, its [Task.beginDate] is shown below the title.
/// The [Task.dueDate] is always shown below the title, in red if an open task is overdue.
/// An upcoming [Task.reminderDate] of an open task that is not a team task is shown with a bell.
class TaskEntryRow extends ConsumerWidget {
  final Task task;
  final bool showDescription;
  final bool showBeginDate;

  const TaskEntryRow({
    super.key,
    required this.task,
    this.showDescription = false,
    this.showBeginDate = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final beginDate = task.beginDate;
    final today = normalizeDate(clock.now());
    final hasNotBegun = beginDate != null && beginDate.isAfter(today);
    final dueDate = task.dueDate;
    final isOverdue = dueDate != null && !task.isDone && dueDate.isBefore(today);
    final reminderDate = task.reminderDate;
    final hasReminder = reminderDate != null && !task.isDone && !task.isTeam && reminderDate.isAfter(clock.now());

    return Padding(
      padding: EdgeInsets.all(10),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () async {
              if (await ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId)) {
                await getTaskDb(ref).setTaskDone(task, !task.isDone);
              }
            },
            child: Icon(
              task.isDone ? Icons.check_box : Icons.check_box_outline_blank,
              color: task.priorityLevel.getColor()
            ),
          ),
          SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(4),
                  onTap: () => TaskDialog.show(context, projectHashId: task.projectHashId, initialTask: task),
                  child: Text(
                    task.title,
                    style: TextStyle(
                      decoration: task.isDone ? TextDecoration.lineThrough : null,
                      color: task.isDone ? theme.colorScheme.onSurface.withValues(alpha: 0.6) : null,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
                ),
                if (showBeginDate && hasNotBegun)
                  Text(
                    l10n.taskBeginsOn(DateFormat.yMMMd().format(beginDate)),
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                if (dueDate != null)
                  Text(
                    isOverdue ? l10n.taskOverdue(DateFormat.yMMMd().format(dueDate)) : l10n.taskDueOn(DateFormat.yMMMd().format(dueDate)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: isOverdue ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                      fontWeight: isOverdue ? FontWeight.bold : null,
                    ),
                  ),
                if (hasReminder)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          DateFormat.yMMMd().add_Hm().format(reminderDate),
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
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
              onTap: () async {
                if (await ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId)) {
                  await getTaskDb(ref).deleteEntry(task.id);
                }
              },
              child: Icon(Icons.delete_outline, color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }
}