import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';

/// Lists [tasks] that were assigned to the user (see [Task.assignedTo]), grouped by their project.
/// Projects are sorted by name, the tasks of a project by [Task.sortOrder].
class AssignedTasksDialog extends ConsumerWidget {
  final List<Task> tasks;

  const AssignedTasksDialog({super.key, required this.tasks});

  static Future<void> show(BuildContext context, List<Task> tasks) {
    return showDialog<void>(context: context, builder: (_) => AssignedTasksDialog(tasks: tasks));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projects = ref.watch(allProjectsMapProvider).value ?? const <String, Project>{};

    final tasksByProject = <String, List<Task>>{};
    for (final task in tasks) {
      (tasksByProject[task.projectHashId] ??= []).add(task);
    }
    for (final projectTasks in tasksByProject.values) {
      projectTasks.sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : a.id.compareTo(b.id));
    }
    String projectName(String projectHashId) => projects[projectHashId]?.name ?? '';
    final projectHashIds = tasksByProject.keys.toList()
      ..sort((a, b) => projectName(a).toLowerCase().compareTo(projectName(b).toLowerCase()));

    return AlertDialog(
      title: Text(l10n.assignedTasksTitle),
      content: SizedBox(
        width: 400,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final projectHashId in projectHashIds) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Row(
                  children: [
                    if (projects[projectHashId] != null) ...[
                      Icon(Icons.circle, size: 12, color: projects[projectHashId]!.color),
                      const SizedBox(width: 8),
                    ],
                    Expanded(child: Text(projectName(projectHashId), style: theme.textTheme.titleSmall)),
                  ],
                ),
              ),
              for (final task in tasksByProject[projectHashId]!)
                Padding(
                  padding: const EdgeInsets.only(left: 20, bottom: 4),
                  child: Text(task.title, overflow: TextOverflow.ellipsis, maxLines: 2),
                ),
            ],
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok))],
    );
  }
}
