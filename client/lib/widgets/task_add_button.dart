import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import 'team_permission.dart';

/// Compact button that opens the dialog to add a Task entry to [projectId].
/// If [color] is set, the button is filled with it.
class TaskAddButton extends ConsumerWidget {
  final int projectId;
  final Color? color;

  const TaskAddButton({
    super.key,
    required this.projectId,
    this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final color = this.color;

    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        child: FilledButton.icon(
          style: color == null
              ? null
              : FilledButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
          onPressed: () async {
            if (await ensureCanCreate(context, ref, projectId: projectId, table: tasksTable) && context.mounted) {
              await TaskDialog.show(context, projectId: projectId);
            }
          },
          icon: Icon(Icons.add),
          label: Text(
            l10n.addTask,
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          )
        ),
      ),
    );
  }
}