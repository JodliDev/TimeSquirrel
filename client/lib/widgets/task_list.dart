import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/tasks_provider.dart';
import 'project_autocomplete_form_field.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';

/// List of the Task entries of [projectHashId], followed by a button to add a new Task entry.
/// Tasks without tags come first.
/// Within the untagged tasks and every group, done tasks are shown after the open ones. Then the tasks are grouped by tag (sorted alphabetically),
/// so a task with several tags is shown in each of their groups. Groups can be collapsed by tapping their header.
/// If [visibleOn] is set, only tasks that have begun on that day are shown (see [Task.beginDate]).
/// Otherwise all tasks are shown, and tasks that have not begun yet show their begin date.
/// If [showProjectSelector] is set, a small button next to the add button opens a menu
/// for showing the tasks of a different project. The selection is local to this list
/// and is reset when [projectHashId] changes.
class TaskList extends ConsumerStatefulWidget {
  final String projectHashId;
  final double fontSize;
  final DateTime? visibleOn;
  final bool showProjectSelector;

  const TaskList({
    super.key,
    required this.projectHashId,
    this.fontSize = 10,
    this.visibleOn,
    this.showProjectSelector = false,
  });

  @override
  ConsumerState<TaskList> createState() => _TaskListState();
}

class _TaskListState extends ConsumerState<TaskList> {
  /// Project selected via the dropdown menu, overriding [TaskList.projectHashId]
  String? _selectedProjectHashId;

  /// Tags whose groups are collapsed
  final _collapsedTags = <String>{};

  @override
  void didUpdateWidget(covariant TaskList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.projectHashId != widget.projectHashId) {
      _selectedProjectHashId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectHashId = _selectedProjectHashId ?? widget.projectHashId;
    final day = widget.visibleOn;
    final provider = day == null
        ? tasksForProjectProvider(projectHashId)
        : visibleTasksForProjectProvider((projectHashId: projectHashId, day: normalizeDate(day)));
    // Done tasks last (in every group), otherwise in the order of the database
    final tasks = [
      for (final isDone in [false, true])
        ...(ref.watch(provider).asData?.value ?? const <Task>[]).where((task) => task.isDone == isDone),
    ];
    final project = ref.watch(projectProvider(projectHashId)).asData?.value;

    Widget taskRow(Widget child) => SizedBox(
      child: Align(alignment: Alignment.center, child: child),
    );
    Widget entryRow(Task task) => taskRow(TaskEntryRow(
      task: task,
      showBeginDate: day == null,
    ));

    final untagged = tasks.where((task) => task.tags.isEmpty);
    final tasksByTag = <String, List<Task>>{};
    for (final task in tasks) {
      for (final tag in task.tags) {
        (tasksByTag[tag] ??= []).add(task);
      }
    }
    final tags = tasksByTag.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final task in untagged) entryRow(task),
        for (final tag in tags) ...[
          _TagHeader(
            tag: tag,
            tasks: tasksByTag[tag]!,
            collapsed: _collapsedTags.contains(tag),
            onTap: () => setState(() {
              if (!_collapsedTags.remove(tag)) _collapsedTags.add(tag);
            }),
          ),
          if (!_collapsedTags.contains(tag))
            for (final task in tasksByTag[tag]!) entryRow(task),
        ],
        taskRow(Row(
          children: [
            Expanded(
              child: TaskAddButton(
                projectHashId: projectHashId,
                color: project?.color,
              ),
            ),
            if (widget.showProjectSelector)
              ProjectAutocompleteFormField(
                tiny: true,
                createTable: tasksTable,
                value: projectHashId,
                onChanged: (project) => setState(() => _selectedProjectHashId = project.syncIdHash),
              ),
          ],
        )),
      ],
    );
  }
}

/// Header of the group of [tasks] with [tag] that collapses or expands the group when tapped.
/// Shows how many of the tasks are done.
class _TagHeader extends StatelessWidget {
  final String tag;
  final List<Task> tasks;
  final bool collapsed;
  final VoidCallback onTap;

  const _TagHeader({required this.tag, required this.tasks, required this.collapsed, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final color = theme.colorScheme.onSurfaceVariant;

    return Tooltip(
      message: collapsed ? l10n.expandTaskGroup : l10n.collapseTaskGroup,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 10, 4),
          child: Row(
            children: [
              Icon(collapsed ? Icons.chevron_right : Icons.expand_more, size: 20, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tag,
                  style: theme.textTheme.labelLarge?.copyWith(color: color),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
              Text(
                '${tasks.where((task) => task.isDone).length} / ${tasks.length}',
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
