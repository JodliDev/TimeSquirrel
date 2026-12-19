import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import '../providers/team_info_provider.dart';
import '../database/task/task_priority.dart';
import 'member_avatar.dart';
import 'task_assign_dialog.dart';
import 'task_dialog.dart';
import 'team_permission.dart';

/// A single Task entry with a checkmark to toggle [Task.isDone], a flag of its priority (if it has one).
/// Tapping the title opens [TaskDialog] to edit or delete the task.
/// If the task has a [Task.description] that is not shown (see [showDescription]), a small icon is shown next to the title.
/// If [showBeginDate] is true and the task has not begun yet, its [Task.beginDate] is shown below the title.
/// The [Task.dueDate] is always shown below the title, in red if an open task is overdue.
/// An upcoming [Task.reminderDate] of an open task that is not a team task is shown with a bell.
/// Team tasks that the user may change have a button to assign them to a team member (see [TaskAssignDialog]). The
/// avatar of the member a task is assigned to is shown in front of the title.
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
    final assignedTo = task.assignedTo;
    final canAssign = task.isTeam &&
        (ref.watch(teamStateProvider).value?.canEdit(
              ownUserId: ref.watch(syncStateProvider).value?.userId,
              table: tasksTable,
              isTeam: true,
              userId: task.userId,
            ) ??
            false);

    return Padding(
      padding: EdgeInsets.symmetric(vertical: 10),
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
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
                      if (!showDescription && task.description.isNotEmpty) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.notes, size: 14, color: theme.colorScheme.onSurfaceVariant),
                      ],
                    ],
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
          if (assignedTo != null) ...[
            _AssigneeAvatar(userId: assignedTo),
            const SizedBox(width: 6),
          ],
          if (canAssign)
            IconButton(
              tooltip: l10n.assignTask,
              visualDensity: VisualDensity.compact,
              iconSize: 20,
              icon: Icon(Icons.person_add_alt_outlined, color: theme.colorScheme.onSurfaceVariant),
              onPressed: () => TaskAssignDialog.show(context, ref, task),
            ),
        ],
      ),
    );
  }
}

/// Small avatar of the team member [userId] that shows the name of the member on hover
class _AssigneeAvatar extends ConsumerWidget {
  final int userId;

  const _AssigneeAvatar({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final members = ref.watch(teamInfoProvider).value?.members;
    final member = members?.where((member) => member.userId == userId).firstOrNull;
    // Members that left the team are only known as former members. Empty while the members are loaded
    final label = member?.userLabel ?? (members == null ? '' : l10n.formerTeamMember);
    final colors = memberColors((members ?? const <TeamMember>[]).map((member) => member.userId), [userId]);

    return Tooltip(
      message: label,
      child: MemberAvatar(label: label, color: colors[userId]!, radius: 10),
    );
  }
}
