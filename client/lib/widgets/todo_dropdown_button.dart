import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/todos_provider.dart';
import 'todo_dialog.dart';

/// Compact button showing the number of ToDos connected to [owner].
/// Opens a floating menu for adding, checking and deleting them.
class ToDoDropdownButton extends ConsumerWidget {
  final ToDoOwner owner;
  final Color color;
  /// Only shows the number of ToDos instead of a full label
  final bool compact;

  const ToDoDropdownButton({
    super.key,
    required this.owner,
    required this.color,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final toDos = ref.watch(toDosForOwnerProvider(owner)).asData?.value ?? [];

    return MenuAnchor(
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(Icons.add),
          onPressed: () => ToDoDialog.show(context, owner: owner),
          child: Text(l10n.addToDo),
        ),
        if (toDos.isNotEmpty)
          const Divider(height: 1),
        for (final toDo in toDos)
          _ToDoMenuEntry(toDo: toDo),
      ],
      builder: (context, controller, child) {
        return Tooltip(
          message: l10n.toDoCount(toDos.length),
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: () => controller.isOpen ? controller.close() : controller.open(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.checklist, size: 11, color: color),
                const SizedBox(width: 2),
                Flexible(
                  child: Text(
                    compact ? toDos.length.toString() : l10n.toDoCount(toDos.length),
                    style: TextStyle(color: color, fontSize: 10),
                    overflow: TextOverflow.clip,
                    softWrap: false,
                    maxLines: 1,
                  ),
                ),
                if (!compact)
                  Icon(
                    controller.isOpen ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                    size: 12,
                    color: color,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ToDoMenuEntry extends ConsumerWidget {
  final ToDo toDo;

  const _ToDoMenuEntry({required this.toDo});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final doneStyle = toDo.isDone
        ? TextStyle(
            decoration: TextDecoration.lineThrough,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
          )
        : null;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 300),
      child: Row(
        children: [
          Checkbox(
            value: toDo.isDone,
            onChanged: (val) => getToDoDb(ref).setDone(toDo, val ?? false),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  toDo.title,
                  style: doneStyle,
                  overflow: TextOverflow.ellipsis,
                ),
                if (toDo.description.isNotEmpty)
                  Text(
                    toDo.description,
                    style: theme.textTheme.bodySmall?.merge(doneStyle),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                  ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.red),
            tooltip: l10n.deleteToDo,
            onPressed: () => getToDoDb(ref).deleteEntry(toDo.id),
          ),
        ],
      ),
    );
  }
}
