import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/tasks_provider.dart';
import 'task_dialog.dart';

/// Compact button showing the number of Task entries of a project.
/// Opens a floating menu to add, check off and delete Task entries.
class TaskDropdownButton extends ConsumerStatefulWidget {
  final int projectId;
  final Color color;
  final double fontSize;

  const TaskDropdownButton({
    super.key,
    required this.projectId,
    required this.color,
    this.fontSize = 10,
  });

  @override
  ConsumerState<TaskDropdownButton> createState() => _TaskDropdownButtonState();
}

class _TaskDropdownButtonState extends ConsumerState<TaskDropdownButton> {
  final _menuController = MenuController();

  Future<void> _addTask() async {
    await TaskDialog.show(context, projectId: widget.projectId);
    if (mounted) {
      _menuController.open();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tasksAsync = ref.watch(tasksForProjectProvider(widget.projectId));
    final tasks = tasksAsync.asData?.value ?? [];

    return MenuAnchor(
      controller: _menuController,
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.add),
          onPressed: _addTask,
          child: Text(l10n.addTask),
        ),
        if (tasks.isNotEmpty)
          const Divider(height: 1),
        for (final task in tasks)
          _TaskMenuEntry(task: task),
      ],
      builder: (context, controller, child) {
        return InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: () => controller.isOpen ? controller.close() : controller.open(),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.checklist, size: widget.fontSize + 1, color: widget.color),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  l10n.tasksCount(tasks.length),
                  style: TextStyle(
                    color: widget.color,
                    fontSize: widget.fontSize,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              Icon(Icons.arrow_drop_down, size: widget.fontSize + 4, color: widget.color),
            ],
          ),
        );
      },
    );
  }
}

class _TaskMenuEntry extends ConsumerWidget {
  final Task task;

  const _TaskMenuEntry({required this.task});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 320),
      child: Row(
        children: [
          Checkbox(
            value: task.isDone,
            onChanged: (value) => getTaskDb(ref).setTaskDone(task, value ?? false),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.title,
                  style: TextStyle(
                    decoration: task.isDone ? TextDecoration.lineThrough : null,
                    color: task.isDone ? theme.disabledColor : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (task.description.isNotEmpty)
                  Text(
                    task.description,
                    style: theme.textTheme.bodySmall,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            color: Colors.red,
            tooltip: l10n.delete,
            onPressed: () => getTaskDb(ref).deleteEntry(task.id),
          ),
        ],
      ),
    );
  }
}
