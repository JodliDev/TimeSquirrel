import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Compact button that opens the dialog to add a Task entry to [projectId].
class TaskAddButton extends StatelessWidget {
  final int projectId;

  const TaskAddButton({
    super.key,
    required this.projectId,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        child: FilledButton.tonalIcon(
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