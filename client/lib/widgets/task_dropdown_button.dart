import 'package:flutter/material.dart';
import 'package:time_squirrel_client/widgets/task_entry_row.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import 'event_card_tile.dart';

/// Button labeled "Show X more" that opens a floating menu listing [tasks].
/// If [includeAddButton] is true, the menu starts with a button to add a new Task entry.
class TaskDropdownButton extends StatefulWidget {
  final int projectId;
  final List<Task> tasks;
  final Color color;
  final Color textColor;
  final double fontSize;
  final bool showLabel;

  const TaskDropdownButton({
    super.key,
    required this.projectId,
    required this.tasks,
    required this.color,
    required this.textColor,
    this.fontSize = 10,
    this.showLabel = true,
  });

  @override
  State<TaskDropdownButton> createState() => _TaskDropdownButtonState();
}

class _TaskDropdownButtonState extends State<TaskDropdownButton> {
  final _menuController = MenuController();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return LayoutBuilder(
      builder: (context, constraints) => MenuAnchor(
        controller: _menuController,
        menuChildren: [
          for (final task in widget.tasks)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth - 24, maxWidth: todoBoxWidth),
                child: TaskEntryRow(task: task, fontSize: 14, showDescription: true),
              ),
            ),
        ],
        builder: (context, controller, child) => SizedBox(
          width: constraints.maxWidth,
          child: FilledButton.tonalIcon(
            onPressed: () => controller.isOpen ? controller.close() : controller.open(),
            icon: Icon(Icons.arrow_drop_down, size: widget.fontSize + 4, color: widget.textColor),
            iconAlignment: IconAlignment.end,
            label: widget.showLabel
                ? Text(
                  l10n.showMoreTasks(widget.tasks.length),
                  style: TextStyle(
                    color: widget.textColor,
                    fontSize: widget.fontSize,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                )
                : SizedBox.shrink(),
            style: FilledButton.styleFrom(
              backgroundColor: widget.color,
            ),
          )
        )
      )
    );
  }
}
