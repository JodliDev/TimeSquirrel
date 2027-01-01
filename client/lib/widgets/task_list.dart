import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../database/task/task_filter.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/share_permissions_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import 'cycle_icon_button.dart';
import 'delete_confirmation_dialog.dart';
import 'task_entry_row.dart';
import 'team_permission.dart';

/// Which done tasks a [TaskList] shows. Open tasks are always shown
enum TaskVisibility {
  /// Only the tasks that were completed on the day of the list (see [Task.completeDate])
  doneOfDay,
  hideDone,
  all,
}

/// Width of the drag handle in front of the tasks
const _handleSize = 18.0;

/// Editable list of the Task entries of [projectHashId]. The titles are edited right in the list (see [TaskEntryRow]):
/// Enter adds an empty task below the current one, and Backspace in an empty title deletes the task.
/// In an empty line, Backspace moves the focus to the task above.
/// The empty line below the open tasks of every group adds a new task to the group as soon as something is entered.
///
/// Tasks without tags come first. Then the tasks are grouped by tag (sorted alphabetically),
/// so a task with several tags is shown in each of their groups. Groups can be collapsed by tapping their header.
/// Within the untagged tasks and every group, done tasks are shown after the open ones and the empty line.
/// Tasks are sorted by [Task.sortOrder] and can be reordered by drag and drop, with the handle or after a long press
/// besides the title. They can only be moved among the tasks with the same done state.
///
/// The buttons at the top toggle which done tasks are shown (starting with [initialVisibility]) and remove all done tasks.
///
/// If [visibleOn] is set, only tasks that have begun on that day are shown (see [Task.beginDate]).
/// Otherwise all tasks are shown, and tasks that have not begun yet show their begin date.
/// If [hideAssignedToOthers] is set, tasks that are assigned to other team members are hidden (see [Task.assignedTo]).
/// If [filter] is set, only the tasks that match it are shown, and there are no buttons at the top (the filter decides
/// which done tasks are shown). Tasks can only be added while the filter is empty, since they might not match it.
class TaskList extends ConsumerStatefulWidget {
  final String projectHashId;
  final double fontSize;
  final DateTime? visibleOn;
  final TaskVisibility initialVisibility;
  final bool hideAssignedToOthers;
  final TaskFilter? filter;

  const TaskList({
    super.key,
    required this.projectHashId,
    this.fontSize = 10,
    this.visibleOn,
    this.initialVisibility = TaskVisibility.all,
    this.hideAssignedToOthers = false,
    this.filter,
  });

  @override
  ConsumerState<TaskList> createState() => _TaskListState();
}

/// A line below the open tasks of a group for a new task. [task] is set as soon as it was added
class _NewTaskLine {
  final rowKey = GlobalKey<TaskEntryRowState>();
  Task? task;
}

class _TaskListState extends ConsumerState<TaskList> {
  late TaskVisibility _visibility = widget.initialVisibility;

  /// Tags whose groups are collapsed
  final _collapsedTags = <String>{};

  /// For every tag (null for the untagged tasks): the new tasks that are still edited, followed by the empty line
  final _newLines = <String?, List<_NewTaskLine>>{};

  /// Keys of the shown rows of existing tasks by their [_rowId], in the order they are shown
  var _rowKeys = <String, GlobalKey<TaskEntryRowState>>{};

  /// [_rowId] of a new task that gets the focus as soon as its row is shown
  String? _pendingFocus;

  bool _isAddingTask = false;

  List<_NewTaskLine> _newLinesOf(String? tag) => _newLines[tag] ??= [_NewTaskLine()];

  /// Identifies the row of [task] in the group of [tag] (null for untagged tasks)
  static String _rowId(Task task, String? tag) => '${task.syncIdHash}/${tag ?? ''}';

  /// Whether the user may change [task]. The providers are watched in [build]
  bool _canEdit(Task task) {
    final share = ref.read(sharePermissionsProvider);
    if (share != null) return share.canEdit;
    if (!task.isTeam) return true;
    return ref.read(teamStateProvider).value?.canEdit(
          ownUserId: ref.read(syncStateProvider).value?.userId,
          table: tasksTable,
          isTeam: true,
          userId: task.userId,
        ) ??
        false;
  }

  bool _isAssignedToOther(Task task) =>
      task.assignedTo != null && task.assignedTo != ref.read(syncStateProvider).value?.userId;

  @override
  Widget build(BuildContext context) {
    final projectHashId = widget.projectHashId;
    final day = widget.visibleOn;
    final filter = widget.filter;
    final share = ref.watch(sharePermissionsProvider);
    final team = ref.watch(teamStateProvider).value;
    ref.watch(syncStateProvider);
    final project = ref.watch(projectProvider(projectHashId)).asData?.value;
    final allTasks = ref.watch(tasksForProjectProvider(projectHashId)).asData?.value ?? const <Task>[];
    final begunTasks = day == null
        ? allTasks
        : ref.watch(visibleTasksForProjectProvider((projectHashId: projectHashId, day: normalizeDate(day)))).asData?.value ?? const <Task>[];

    final canAdd = (filter?.isEmpty ?? true) &&
        (share?.canCreate ?? (!(project?.isTeam ?? false) || (team?.canCreate(tasksTable) ?? false)));

    final doneDay = normalizeDate(day ?? clock.now());
    bool isDoneVisible(Task task) => switch (_visibility) {
      TaskVisibility.all => true,
      TaskVisibility.hideDone => false,
      TaskVisibility.doneOfDay => task.completeDate != null && normalizeDate(task.completeDate!.toLocal()) == doneDay,
    };
    final newTaskIds = {for (final line in _newLines.values.expand((lines) => lines)) line.task?.id};
    bool isVisible(Task task) =>
        !newTaskIds.contains(task.id) &&
        (!task.isDone || filter != null || isDoneVisible(task)) &&
        (!widget.hideAssignedToOthers || !_isAssignedToOther(task)) &&
        (filter?.matches(task) ?? true);
    // Done tasks last (in every group), otherwise by their sort order
    final tasks = [
      for (final isDone in [false, true])
        ...begunTasks.where((task) => task.isDone == isDone && isVisible(task)),
    ];

    final oldRowKeys = _rowKeys;
    _rowKeys = {};
    Widget reorderableTasks(String? tag, List<Task> tasks, {required bool isDone}) {
      for (final task in tasks) {
        final id = _rowId(task, tag);
        _rowKeys[id] = oldRowKeys[id] ?? GlobalKey<TaskEntryRowState>();
      }
      return _ReorderableTasks(
        key: ValueKey((tag, isDone)),
        tasks: tasks,
        onMove: _moveTask,
        rowBuilder: (task) {
          final id = _rowId(task, tag);
          return TaskEntryRow(
            key: _rowKeys[id],
            task: task,
            canEdit: _canEdit(task),
            showBeginDate: day == null,
            autofocus: id == _pendingFocus,
            onAutofocused: () => _pendingFocus = null,
            onSubmitted: canAdd ? () => _addTaskBelow(task, tag) : null,
            onDelete: () => _deleteTask(task, tag),
          );
        },
      );
    }

    List<Widget> group(String? tag, List<Task> tasks) => [
      reorderableTasks(tag, tasks.where((task) => !task.isDone).toList(), isDone: false),
      for (final line in _newLinesOf(tag))
        if (canAdd || line.task != null) _buildNewTaskLine(line, tag, allTasks),
      reorderableTasks(tag, tasks.where((task) => task.isDone).toList(), isDone: true),
    ];

    final untagged = tasks.where((task) => task.tags.isEmpty).toList();
    final tasksByTag = <String, List<Task>>{};
    for (final task in tasks) {
      for (final tag in task.tags) {
        (tasksByTag[tag] ??= []).add(task);
      }
    }
    // A group stays visible while its only task is still edited in the line for new tasks
    for (final MapEntry(key: tag, value: lines) in _newLines.entries) {
      if (tag != null && lines.any((line) => line.task != null)) tasksByTag[tag] ??= [];
    }
    final tags = tasksByTag.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (filter == null) _buildToolbar(allTasks),
        ...group(null, untagged),
        for (final tag in tags) ...[
          _TagHeader(
            tag: tag,
            tasks: [...tasksByTag[tag]!, for (final line in _newLinesOf(tag)) if (line.task case final task?) task],
            collapsed: _collapsedTags.contains(tag),
            onTap: () => setState(() {
              if (!_collapsedTags.remove(tag)) _collapsedTags.add(tag);
              // Their rows are gone, so they do not report anymore that they are not edited
              _newLinesOf(tag).removeWhere((line) => line.task != null);
            }),
          ),
          if (!_collapsedTags.contains(tag)) ...group(tag, tasksByTag[tag]!),
        ],
      ],
    );
  }

  Widget _buildToolbar(List<Task> allTasks) {
    final l10n = AppLocalizations.of(context)!;
    final canDelete = ref.watch(sharePermissionsProvider)?.canDelete ?? true;
    // Also the ones that are hidden by the visibility, but not the ones this list never shows or the user may not delete
    final removableTasks = [
      for (final task in allTasks)
        if (task.isDone && _canEdit(task) && !(widget.hideAssignedToOthers && _isAssignedToOther(task))) task,
    ];
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        CycleIconButton<TaskVisibility>(
          values: TaskVisibility.values,
          value: _visibility,
          icon: (visibility) => switch (visibility) {
            TaskVisibility.doneOfDay => Icons.today,
            TaskVisibility.hideDone => Icons.visibility_off,
            TaskVisibility.all => Icons.visibility,
          },
          tooltip: (visibility) => switch (visibility) {
            TaskVisibility.doneOfDay => l10n.doneTasksOfDayShown,
            TaskVisibility.hideDone => l10n.doneTasksHidden,
            TaskVisibility.all => l10n.doneTasksShown,
          },
          onChanged: (visibility) => setState(() => _visibility = visibility),
        ),
        SizedBox(width: 8),
        if (canDelete)
          // Shrinks on narrow screens with a large font
          Flexible(
            child: FilledButton.icon(
              icon: const Icon(Icons.delete_sweep),
              label: Text(l10n.removeDoneTasks, maxLines: 1, overflow: TextOverflow.ellipsis),
              onPressed: removableTasks.isEmpty ? null : () => _removeDoneTasks(removableTasks),
            ),
          ),
      ],
    );
  }

  Widget _buildNewTaskLine(_NewTaskLine line, String? tag, List<Task> allTasks) {
    final addedTask = line.task;
    final task = addedTask == null ? null : allTasks.where((task) => task.id == addedTask.id).firstOrNull ?? addedTask;
    final share = ref.watch(sharePermissionsProvider);
    // Only the rows above this line are built yet
    final rowAbove = _rowKeys.values.lastOrNull;
    return Padding(
      key: ObjectKey(line),
      // Aligned with the tasks behind their drag handle
      padding: const EdgeInsets.only(left: _handleSize),
      child: TaskEntryRow(
        key: line.rowKey,
        task: task,
        canEdit: task == null || _canEdit(task),
        // A link that can only add tasks can not change the title anymore after the task was added
        createWhileTyping: share == null || share.canEdit,
        onCreate: (title) => _addNewTask(line, tag, title),
        onSubmitted: () => _focusEmptyLine(tag),
        onLeaveEmptyLine: () => rowAbove?.currentState?.focus(),
        onEditingDone: () {
          if (mounted && line.task != null) setState(() => _newLinesOf(tag).remove(line));
        },
        onDelete: task == null ? null : () async {
          _focusEmptyLine(tag);
          await getTaskDb(ref).deleteEntry(task.id);
        },
      ),
    );
  }

  void _focusEmptyLine(String? tag) => _newLinesOf(tag).last.rowKey.currentState?.focus();

  Future<Task> _addNewTask(_NewTaskLine line, String? tag, String title) async {
    final task = await getTaskDb(ref).addTaskAtEnd(
      title: title,
      tags: [if (tag != null) tag],
      projectHashId: widget.projectHashId,
    );
    if (mounted) {
      setState(() {
        line.task = task;
        _newLinesOf(tag).add(_NewTaskLine());
      });
      // The empty line has to exist before it can be focused
      await WidgetsBinding.instance.endOfFrame;
    }
    return task;
  }

  /// Adds an empty task below [task] (in the group of [tag]) and focuses it
  Future<void> _addTaskBelow(Task task, String? tag) async {
    if (_isAddingTask) return;
    _isAddingTask = true;
    try {
      final newTask = await getTaskDb(ref).addEmptyTaskAfter(task, tags: [if (tag != null) tag], canEdit: _canEdit);
      if (!mounted) return;
      final id = _rowId(newTask, tag);
      final row = _rowKeys[id]?.currentState;
      if (row != null) {
        row.focus();
      } else {
        setState(() => _pendingFocus = id);
      }
    } finally {
      _isAddingTask = false;
    }
  }

  /// Deletes [task] and focuses the task above its row in the group of [tag] (or below it, if it is the first one)
  Future<void> _deleteTask(Task task, String? tag) async {
    final ids = _rowKeys.keys.toList();
    final index = ids.indexOf(_rowId(task, tag));
    bool isOther(String id) => !id.startsWith('${task.syncIdHash}/');
    final neighbor = ids.take(index < 0 ? 0 : index).where(isOther).lastOrNull ?? ids.skip(index + 1).where(isOther).firstOrNull;
    final row = neighbor == null ? null : _rowKeys[neighbor]?.currentState;
    row == null ? _focusEmptyLine(tag) : row.focus();
    await getTaskDb(ref).deleteEntry(task.id);
  }

  Future<void> _removeDoneTasks(List<Task> tasks) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await confirmDelete(
      context,
      title: l10n.removeDoneTasks,
      message: l10n.removeDoneTasksConfirmation(tasks.length),
    );
    if (confirmed && mounted) await getTaskDb(ref).deleteTasks(tasks);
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

/// [tasks] (either the open or the done ones of a group) that can be reordered by drag and drop.
/// A dropped task is moved right after the task above it or, if there is none, right before the task below it
/// (see [TaskDao.moveTask]).
class _ReorderableTasks extends StatelessWidget {
  final List<Task> tasks;
  final Widget Function(Task task) rowBuilder;
  final Future<void> Function(Task task, {Task? after, Task? before}) onMove;

  const _ReorderableTasks({super.key, required this.tasks, required this.rowBuilder, required this.onMove});

  /// [newIndex] is the index of the task in the list without it (see [ReorderableListView.onReorderItem])
  void _onReorder(int oldIndex, int newIndex) {
    if (newIndex == oldIndex) return;
    final list = [...tasks];
    final task = list.removeAt(oldIndex);
    onMove(
      task,
      after: newIndex > 0 ? list[newIndex - 1] : null,
      before: newIndex < list.length ? list[newIndex] : null,
    );
  }

  @override
  Widget build(BuildContext context) {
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
              // Also on touch devices, since a long press on the title selects its text
              ReorderableDragStartListener(
                index: index,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Icon(Icons.drag_indicator, size: _handleSize, color: Theme.of(context).colorScheme.onSurfaceVariant),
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
