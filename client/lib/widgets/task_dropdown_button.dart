import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/tasks_provider.dart';
import 'event_card_tile.dart';
import 'task_dialog.dart';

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

/// Compact button that opens the dialog to add a Task entry to [projectId].
class AddTaskButton extends StatelessWidget {
  final int projectId;
  final Color textColor;
  final Color color;
  final double fontSize;
  final bool showLabel;

  const AddTaskButton({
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

/// A single Task entry with a checkmark to toggle [Task.isDone] and a delete button.
/// Uses the theme colors if [textColor] is null.
class TaskEntryRow extends ConsumerWidget {
  final Task task;
  final double fontSize;
  final Color? textColor;
  final bool showDescription;

  const TaskEntryRow({
    super.key,
    required this.task,
    this.fontSize = 10,
    this.textColor,
    this.showDescription = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final textColor = this.textColor ?? theme.colorScheme.onSurface;
    final iconSize = fontSize + 4;

    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => getTaskDb(ref).setTaskDone(task, !task.isDone),
          child: Icon(
            task.isDone ? Icons.check_box : Icons.check_box_outline_blank,
            size: iconSize,
            color: textColor,
          ),
        ),
        SizedBox(width: fontSize / 3),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                task.title,
                style: TextStyle(
                  fontSize: fontSize,
                  decoration: task.isDone ? TextDecoration.lineThrough : null,
                  color: task.isDone ? textColor.withValues(alpha: 0.6) : textColor,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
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
        Tooltip(
          message: l10n.delete,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => getTaskDb(ref).deleteEntry(task.id),
            child: Icon(Icons.delete_outline, size: iconSize, color: this.textColor ?? Colors.red),
          ),
        ),
      ],
    );
  }
}
