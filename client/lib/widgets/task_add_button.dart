import 'package:flutter/material.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Compact button that opens the dialog to add a Task entry to [projectId].
class TaskAddButton extends StatelessWidget {
  final int projectId;
  final Color textColor;
  final Color color;
  final double fontSize;
  final bool showLabel;

  const TaskAddButton({
    super.key,
    required this.projectId,
    required this.textColor,
    required this.color,
    this.fontSize = 10,
    this.showLabel = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) => SizedBox(
        width: constraints.maxWidth,
        child: FilledButton.tonalIcon(
          onPressed: () => TaskDialog.show(context, projectId: projectId),
          icon: Icon(Icons.add, size: fontSize + 4, color: textColor),
          iconAlignment: showLabel ? IconAlignment.start : IconAlignment.end,
          label: showLabel
              ? Text(
            l10n.addTask,
            style: TextStyle(color: textColor, fontSize: fontSize),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          )
              : SizedBox.shrink(),
          style: FilledButton.styleFrom(
            backgroundColor: color,
          ),
        ),
      ),
    );
  }
}