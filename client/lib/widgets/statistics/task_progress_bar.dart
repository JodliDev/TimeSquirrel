import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/tasks_provider.dart';

/// Progress bar of the done tasks of [projectHashId].
class TaskProgressBar extends ConsumerWidget {
  final String projectHashId;
  final Color color;

  const TaskProgressBar({super.key, required this.projectHashId, required this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final tasks = ref.watch(tasksForProjectProvider(projectHashId)).asData?.value ?? const [];
    final labelStyle = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    if (tasks.isEmpty) {
      return Text(l10n.noTasks, style: labelStyle);
    }
    final done = tasks.where((task) => task.isDone).length;

    return Row(
      children: [
        Expanded(
          child: LinearProgressIndicator(
            value: done / tasks.length,
            color: color,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 12),
        Text(l10n.tasksDone(done, tasks.length), style: labelStyle),
      ],
    );
  }
}
