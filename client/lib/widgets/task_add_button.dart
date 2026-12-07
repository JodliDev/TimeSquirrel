import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Compact button that opens the dialog to add a Task entry to [projectId].
/// If [color] is set, the button is filled with it.
class TaskAddButton extends StatelessWidget {
  final int projectId;
  final Color? color;

  const TaskAddButton({
    super.key,
    required this.projectId,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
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
          onPressed: () => TaskDialog.show(context, projectId: projectId),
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