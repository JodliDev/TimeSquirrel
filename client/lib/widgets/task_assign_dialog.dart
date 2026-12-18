import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import '../providers/team_info_provider.dart';
import 'member_avatar.dart';
import 'team_permission.dart';

/// Choice of a [TaskAssignDialog]: the userId of the team member, null to remove the assignment
typedef TaskAssignment = ({int? userId});

/// Lets the user choose the team member a team task is assigned to (see [Task.assignedTo]).
/// "Assign to myself" is the first option, followed by the other members.
class TaskAssignDialog extends ConsumerWidget {
  /// The member the task is currently assigned to
  final int? assignedTo;

  const TaskAssignDialog({super.key, this.assignedTo});

  /// Opens the dialog for [task] and saves the chosen member, if the user is allowed to change the task
  static Future<void> show(BuildContext context, WidgetRef ref, Task task) async {
    final taskDb = getTaskDb(ref);
    if (!await ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId) || !context.mounted) {
      return;
    }
    final assignment = await showDialog<TaskAssignment>(
      context: context,
      builder: (_) => TaskAssignDialog(assignedTo: task.assignedTo),
    );
    if (assignment != null && assignment.userId != task.assignedTo) {
      await taskDb.assignTask(task, assignment.userId);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final ownUserId = ref.watch(syncStateProvider).value?.userId;
    final info = ref.watch(teamInfoProvider);
    final members = info.value?.members ?? const <TeamMember>[];
    final colors = memberColors(members.map((member) => member.userId));
    final self = members.where((member) => member.userId == ownUserId).firstOrNull;
    final others = members.where((member) => member.userId != ownUserId).toList()
      ..sort((a, b) => a.userLabel.toLowerCase().compareTo(b.userLabel.toLowerCase()));

    Widget option({required String title, required Widget leading, required int? userId}) => ListTile(
          leading: leading,
          title: Text(title),
          trailing: userId != null && userId == assignedTo ? Icon(Icons.check, color: theme.colorScheme.primary) : null,
          onTap: () => Navigator.pop(context, (userId: userId)),
        );
    Widget avatar(TeamMember member) =>
        MemberAvatar(label: member.userLabel, color: colors[member.userId]!, radius: 16);

    return SimpleDialog(
      title: Text(l10n.assignTaskTitle),
      children: [
        if (info.value == null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: info.hasError && !info.isLoading
                  ? Text(errorMessage(info.error!), style: TextStyle(color: theme.colorScheme.error))
                  : const CircularProgressIndicator(),
            ),
          )
        else ...[
          if (self != null) option(title: l10n.assignToMyself, leading: avatar(self), userId: self.userId),
          for (final member in others) option(title: member.userLabel, leading: avatar(member), userId: member.userId),
        ],
        if (assignedTo != null)
          option(
            title: l10n.removeAssignment,
            leading: const SizedBox(width: 32, child: Icon(Icons.person_remove_outlined)),
            userId: null,
          ),
      ],
    );
  }
}
