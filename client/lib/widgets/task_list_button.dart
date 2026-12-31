import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import 'task_list.dart';

/// Button that opens the [TaskList] of [project] in a full screen dialog.
/// Without a [project], the button is disabled.
class TaskListButton extends StatelessWidget {
  final Project? project;

  /// Background color of the button, faded while it is disabled
  final Color color;

  const TaskListButton({super.key, required this.project, required this.color});

  @override
  Widget build(BuildContext context) {
    final project = this.project;
    final onColor = Theme.of(context).colorScheme.onPrimary;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: onColor,
        disabledBackgroundColor: color.withValues(alpha: 0.4),
        disabledForegroundColor: onColor,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: const Icon(Icons.checklist, size: 18),
      label: Text(AppLocalizations.of(context)!.tasks, maxLines: 1, overflow: TextOverflow.ellipsis),
      onPressed: project == null ? null : () => _open(context, project),
    );
  }

  Future<void> _open(BuildContext context, Project project) {
    final visibleOn = clock.now();
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
            title: Text(AppLocalizations.of(context)!.tasks),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: TaskList(
                projectHashId: project.syncIdHash,
                fontSize: 14,
                visibleOn: visibleOn,
                showProjectSelector: true,
                hideOldDoneTasks: true,
                hideAssignedToOthers: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
