import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/task/task_filter.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import 'project_autocomplete_form_field.dart';
import 'task_add_button.dart';
import 'task_entry_row.dart';
import 'team_permission.dart';

/// List of the Task entries of [projectHashId], followed by a button to add a new Task entry.
/// Tasks without tags come first.
/// Within the untagged tasks and every group, done tasks are shown after the open ones.
/// Tasks are sorted by [Task.sortOrder] and can be reordered by drag and drop (after a long press,
/// or with the handle on desktop). They can only be moved among the tasks with the same done state. Then the tasks are grouped by tag (sorted alphabetically),
/// so a task with several tags is shown in each of their groups. Groups can be collapsed by tapping their header.
/// If [visibleOn] is set, only tasks that have begun on that day are shown (see [Task.beginDate]).
/// Otherwise all tasks are shown, and tasks that have not begun yet show their begin date.
/// If [showProjectSelector] is set, a small button next to the add button opens a menu
/// for showing the tasks of a different project. The selection is local to this list
/// and is reset when [projectHashId] changes.
/// If [hideOldDoneTasks] is set, done tasks are only shown if they were completed less than
/// [recentlyDoneDuration] ago (see [Task.completeDate]).
/// If [hideAssignedToOthers] is set, tasks that are assigned to other team members are hidden (see [Task.assignedTo]).
/// If [filter] is set, only the tasks that match it are shown.
/// If [showAddButton] is false, the button for adding tasks (and the project selector next to it) is hidden.
class TaskList extends ConsumerStatefulWidget {
  final String projectHashId;
  final double fontSize;
  final DateTime? visibleOn;
  final bool showProjectSelector;
  final bool hideOldDoneTasks;
  final bool hideAssignedToOthers;
  final TaskFilter? filter;
  final bool showAddButton;

  /// How long done tasks stay visible if [hideOldDoneTasks] is set
  static const recentlyDoneDuration = Duration(hours: 12);

  const TaskList({
    super.key,
    required this.projectHashId,
    this.fontSize = 10,
    this.visibleOn,
    this.showProjectSelector = false,
    this.hideOldDoneTasks = false,
    this.hideAssignedToOthers = false,
    this.filter,
    this.showAddButton = true,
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
    final doneThreshold = clock.now().subtract(TaskList.recentlyDoneDuration);
    final ownUserId = widget.hideAssignedToOthers ? ref.watch(syncStateProvider).value?.userId : null;
    bool isVisible(Task task) =>
        (!widget.hideOldDoneTasks || !task.isDone || (task.completeDate?.isAfter(doneThreshold) ?? false)) &&
        (!widget.hideAssignedToOthers || task.assignedTo == null || task.assignedTo == ownUserId) &&
        (widget.filter?.matches(task) ?? true);
    // Done tasks last (in every group), otherwise by their sort order
    final tasks = [
      for (final isDone in [false, true])
        ...(ref.watch(provider).asData?.value ?? const <Task>[])
            .where((task) => task.isDone == isDone && isVisible(task)),
    ];
    final project = ref.watch(projectProvider(projectHashId)).asData?.value;

    Widget taskRow(Widget child) => SizedBox(
      child: Align(alignment: Alignment.center, child: child),
    );
    Widget reorderableTasks(String key, List<Task> tasks) => _ReorderableTasks(
      key: ValueKey(key),
      tasks: tasks,
      onMove: _moveTask,
      rowBuilder: (task) => taskRow(TaskEntryRow(
        task: task,
        showBeginDate: day == null,
      )),
    );

    final untagged = tasks.where((task) => task.tags.isEmpty).toList();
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
        reorderableTasks('', untagged),
        for (final tag in tags) ...[
          _TagHeader(
            tag: tag,
            tasks: tasksByTag[tag]!,
            collapsed: _collapsedTags.contains(tag),
            onTap: () => setState(() {
              if (!_collapsedTags.remove(tag)) _collapsedTags.add(tag);
            }),
          ),
          if (!_collapsedTags.contains(tag)) reorderableTasks('tag:$tag', tasksByTag[tag]!),
        ],
        if (widget.showAddButton) taskRow(Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TaskAddButton(
              projectHashId: projectHashId,
              color: project?.color,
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

  Future<void> _moveTask(Task task, {Task? after, Task? before}) async {
    await getTaskDb(ref).moveTask(
      task,
      after: after,
      before: before,
      canEdit: (task) => ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId),
    );
  }
}

/// [tasks] (the open ones followed by the done ones) that can be reordered by drag and drop.
/// A dropped task is moved right after the task above it or, if there is none, right before the task below it
/// (see [TaskDao.moveTask]). Tasks are only dropped among the tasks with the same done state.
class _ReorderableTasks extends StatelessWidget {
  final List<Task> tasks;
  final Widget Function(Task task) rowBuilder;
  final Future<void> Function(Task task, {Task? after, Task? before}) onMove;

  const _ReorderableTasks({super.key, required this.tasks, required this.rowBuilder, required this.onMove});

  /// Whether a drag handle is shown (on touch devices, tasks are dragged after a long press only)
  static bool get _showHandle => switch (defaultTargetPlatform) {
    TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
    _ => false,
  };

  /// [newIndex] is the index of the task in the list without it (see [ReorderableListView.onReorderItem])
  void _onReorder(int oldIndex, int newIndex) {
    final list = [...tasks];
    final task = list.removeAt(oldIndex);
    // Kept among the tasks with the same done state
    final openCount = list.where((t) => !t.isDone).length;
    newIndex = task.isDone ? newIndex.clamp(openCount, list.length) : newIndex.clamp(0, openCount);
    if (newIndex == oldIndex) return;

    final previous = newIndex > 0 ? list[newIndex - 1] : null;
    final next = newIndex < list.length ? list[newIndex] : null;
    onMove(
      task,
      after: previous?.isDone == task.isDone ? previous : null,
      before: next?.isDone == task.isDone ? next : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final showHandle = _showHandle;
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: tasks.length,
      onReorderItem: _onReorder,
      itemBuilder: (context, index) {
        final task = tasks[index];
        return ReorderableDelayedDragStartListener(
          key: ValueKey(task.syncIdHash),
          index: index,
          child: Row(
            children: [
              if (showHandle)
                ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Icon(Icons.drag_indicator, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              Expanded(child: rowBuilder(task)),
            ],
          ),
        );
      },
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
    final color = theme.colorScheme.onSurfaceVariant;

    return InkWell(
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
    );
  }
}
