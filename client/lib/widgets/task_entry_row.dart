import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../database/task/task_dao.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/share_permissions_provider.dart';
import '../providers/tasks_provider.dart';
import '../providers/team_info_provider.dart';
import '../database/task/task_priority.dart';
import 'delete_confirmation_dialog.dart';
import 'member_avatar.dart';
import 'task_assign_dialog.dart';
import 'task_dialog.dart';
import 'team_permission.dart';

/// A single Task entry with a checkmark to toggle [Task.isDone] (in the color of its priority), a text field for its
/// title and a button that opens [TaskDialog] to edit everything else or to delete the task.
/// Without a [task], it is an empty line that adds a task with [onCreate] as soon as something is entered.
///
/// The title is saved when the text field loses the focus, on Enter, and when the app goes to the background.
/// If the task has a [Task.description], a small icon is shown next to the title.
/// If [showBeginDate] is true and the task has not begun yet, its [Task.beginDate] is shown below the title.
/// The [Task.dueDate] is always shown below the title, in red if an open task is overdue.
/// An upcoming [Task.reminderDate] of an open task that is not a team task is shown with a bell.
/// Team tasks that the user may change have a button to assign them to a team member (see [TaskAssignDialog]). The
/// avatar of the member a task is assigned to is shown behind the title.
class TaskEntryRow extends ConsumerStatefulWidget {
  final Task? task;

  /// Whether the title can be changed
  final bool canEdit;
  final bool showBeginDate;

  /// Focuses the title when the row is shown for the first time, and calls [onAutofocused]
  final bool autofocus;
  final VoidCallback? onAutofocused;

  /// Adds the task of an empty line. Called with the first text that is entered or, if [createWhileTyping] is false,
  /// when the title is completely entered
  final Future<Task> Function(String title)? onCreate;
  final bool createWhileTyping;

  /// Called after Enter was pressed and the title was saved. If null, Enter only closes the keyboard
  final VoidCallback? onSubmitted;

  /// Called after the title lost the focus and was saved
  final VoidCallback? onEditingDone;

  /// Deletes the task. Called when Backspace is pressed while the title is empty
  final Future<void> Function()? onDelete;

  /// Called when Backspace is pressed in an empty line (without a task)
  final VoidCallback? onLeaveEmptyLine;

  const TaskEntryRow({
    super.key,
    required this.task,
    this.canEdit = true,
    this.showBeginDate = false,
    this.autofocus = false,
    this.onAutofocused,
    this.onCreate,
    this.createWhileTyping = true,
    this.onSubmitted,
    this.onEditingDone,
    this.onDelete,
    this.onLeaveEmptyLine,
  });

  @override
  ConsumerState<TaskEntryRow> createState() => TaskEntryRowState();
}

class TaskEntryRowState extends ConsumerState<TaskEntryRow> {
  /// On-screen keyboards do not report Backspace in an empty text field. So a focused empty title contains this
  /// invisible character there, and Backspace removes it
  static const _placeholder = '\u200B';

  /// While Backspace is held down to clear the title, the task is not deleted: the title has to be empty for this long
  static const _deleteDelay = Duration(milliseconds: 300);

  static bool get _usesPlaceholder => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  late final TaskDao _taskDao = getTaskDb(ref);
  final _focusNode = FocusNode();
  AppLifecycleListener? _lifecycleListener;

  /// The title in the database, as far as it is known
  late String _savedTitle = widget.task?.title ?? '';
  late final _controller = TextEditingController(text: _savedTitle);

  /// The task that is (or was) added by this line
  Future<Task>? _creation;
  Task? _createdTask;

  bool _isDeleting = false;
  bool _isDeleted = false;
  DateTime? _lastErased;

  /// The entered title. Only trimmed if it was changed
  String get _title {
    final text = _controller.text.replaceAll(_placeholder, '');
    return text == _savedTitle ? text : text.trim();
  }

  /// The task with the entered title, which may not be saved yet
  Task? get _task => (widget.task ?? _createdTask)?.copyWith(title: _title);

  @override
  void initState() {
    super.initState();
    // Initialized now, since ref can not be used in dispose()
    _taskDao;
    _focusNode.addListener(_onFocusChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        focus();
        widget.onAutofocused?.call();
      });
    }
  }

  @override
  void didUpdateWidget(covariant TaskEntryRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final title = widget.task?.title;
    if (title == null || title == oldWidget.task?.title || title == _savedTitle) return;
    // Changed somewhere else. A title that is being edited is kept
    final isEdited = _title != _savedTitle;
    _savedTitle = title;
    if (!isEdited) {
      _setText(title);
      _updatePlaceholder();
    }
  }

  @override
  void dispose() {
    _save();
    _lifecycleListener?.dispose();
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  /// Focuses the title with the cursor at its end
  void focus() {
    _focusNode.requestFocus();
    _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
  }

  void _setText(String text) {
    _controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }

  void _updatePlaceholder() {
    final needsPlaceholder = _usesPlaceholder && _focusNode.hasFocus && widget.canEdit;
    if (needsPlaceholder && _controller.text.isEmpty) {
      _setText(_placeholder);
    } else if (!needsPlaceholder && _controller.text == _placeholder) {
      _setText('');
    }
  }

  Future<void> _onFocusChanged() async {
    _updatePlaceholder();
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    if (_focusNode.hasFocus) {
      _lifecycleListener = AppLifecycleListener(onInactive: _save, onHide: _save);
      return;
    }
    await _save();
    if (mounted && !_focusNode.hasFocus) widget.onEditingDone?.call();
  }

  Future<void> _create() async {
    final title = _title;
    _savedTitle = title;
    final creation = _creation = widget.onCreate!(title);
    _createdTask = await creation;
  }

  /// Saves the entered title, or adds the task if this is an empty line
  Future<void> _save() async {
    if (_isDeleted) return;
    if (widget.task == null && _creation == null) {
      // The list is needed for adding a task
      if (!mounted || widget.onCreate == null || _title.isEmpty) return;
      await _create();
      return;
    }
    final task = widget.task ?? await _creation!;
    final title = _title;
    if (_isDeleted || title == _savedTitle) return;
    _savedTitle = title;
    await _taskDao.updateTitle(task.id, title);
  }

  void _onChanged(String _) {
    if (widget.task == null && _creation == null && widget.createWhileTyping && _title.isNotEmpty) _create();
  }

  Future<void> _onSubmitted() async {
    // An empty line stays focused
    if (_title.isEmpty && widget.task == null && _creation == null) return;
    await _save();
    if (!mounted) return;
    final onSubmitted = widget.onSubmitted;
    onSubmitted == null ? _focusNode.unfocus() : onSubmitted();
  }

  /// Adds and removes the [_placeholder], and notices when Backspace removed it
  TextEditingValue _formatTitle(TextEditingValue oldValue, TextEditingValue newValue) {
    if (!_usesPlaceholder) return newValue;
    if (newValue.text.isEmpty) {
      final now = clock.now();
      final lastErased = _lastErased;
      _lastErased = now;
      if (oldValue.text == _placeholder && (lastErased == null || now.difference(lastErased) >= _deleteDelay)) {
        _onBackspaceInEmptyTitle();
      }
      return const TextEditingValue(text: _placeholder, selection: TextSelection.collapsed(offset: 1));
    }
    final index = newValue.text.indexOf(_placeholder);
    if (index < 0 || newValue.text == _placeholder) return newValue;
    int shift(int offset) => offset > index ? offset - 1 : offset;
    return TextEditingValue(
      text: newValue.text.replaceRange(index, index + 1, ''),
      selection: newValue.selection.copyWith(
        baseOffset: shift(newValue.selection.baseOffset),
        extentOffset: shift(newValue.selection.extentOffset),
      ),
      composing: newValue.composing.isValid
          ? TextRange(start: shift(newValue.composing.start), end: shift(newValue.composing.end))
          : TextRange.empty,
    );
  }

  /// Physical keyboards. Not when the key is held down (see [_deleteDelay])
  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final isEmpty = _controller.text.isEmpty || _controller.text == _placeholder;
    if (event.logicalKey != LogicalKeyboardKey.backspace || event is KeyUpEvent || !isEmpty) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) _onBackspaceInEmptyTitle();
    return KeyEventResult.handled;
  }

  Future<void> _onBackspaceInEmptyTitle() async {
    final task = _task;
    if (task == null) {
      // Not while the task is still being added
      if (_creation == null) widget.onLeaveEmptyLine?.call();
      return;
    }
    final onDelete = widget.onDelete;
    if (_isDeleting || onDelete == null || !widget.canEdit) return;
    if (!(ref.read(sharePermissionsProvider)?.canDelete ?? true)) return;
    _isDeleting = true;
    try {
      if (task.description.trim().isNotEmpty) {
        final l10n = AppLocalizations.of(context)!;
        final confirmed = await confirmDelete(
          context,
          title: l10n.deleteTask,
          message: l10n.deleteTaskWithDescriptionConfirmation,
        );
        if (!confirmed) return;
      }
      _isDeleted = true;
      await onDelete();
    } finally {
      _isDeleting = false;
    }
  }

  Future<void> _toggleDone(Task task) async {
    if (!await ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId)) return;
    _savedTitle = task.title;
    await _taskDao.setTaskDone(task, !task.isDone);
  }

  Future<void> _openDialog() async {
    await _save();
    final task = _task;
    if (!mounted || task == null) return;
    await TaskDialog.show(context, projectHashId: task.projectHashId, initialTask: task);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final task = widget.task;
    final isDone = task?.isDone ?? false;
    final beginDate = task?.beginDate;
    final today = normalizeDate(clock.now());
    final hasNotBegun = beginDate != null && beginDate.isAfter(today);
    final dueDate = task?.dueDate;
    final isOverdue = dueDate != null && !isDone && dueDate.isBefore(today);
    final reminderDate = task?.reminderDate;
    final hasReminder = reminderDate != null && !isDone && !task!.isTeam && reminderDate.isAfter(clock.now());
    final assignedTo = task?.assignedTo;
    final titleStyle = theme.textTheme.bodyMedium?.copyWith(
      decoration: isDone ? TextDecoration.lineThrough : null,
      color: isDone ? theme.colorScheme.onSurface.withValues(alpha: 0.6) : null,
    );

    // Part of the tap region of the text field, so it keeps the focus when a button of the row is pressed
    return TextFieldTapRegion(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: task == null ? null : () => _toggleDone(_task!),
              child: Icon(
                task == null ? Icons.add : (isDone ? Icons.check_box : Icons.check_box_outline_blank),
                color: task == null ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6) : task.priorityLevel.getColor(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onKeyEvent: _onKeyEvent,
                    child: TextField(
                      controller: _controller,
                      focusNode: _focusNode,
                      readOnly: !widget.canEdit,
                      // Desktop and web select the whole title otherwise, e.g. after the task below was deleted
                      selectAllOnFocus: false,
                      style: titleStyle,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration.collapsed(hintText: null),
                      inputFormatters: [TextInputFormatter.withFunction(_formatTitle)],
                      onChanged: _onChanged,
                      // Keeps the focus (and the keyboard) until the next task is focused
                      onEditingComplete: () {},
                      onSubmitted: (_) => _onSubmitted(),
                    ),
                  ),
                  if (widget.showBeginDate && hasNotBegun)
                    Text(
                      l10n.taskBeginsOn(DateFormat.yMMMd().format(beginDate)),
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  if (dueDate != null)
                    Text(
                      isOverdue ? l10n.taskOverdue(DateFormat.yMMMd().format(dueDate)) : l10n.taskDueOn(DateFormat.yMMMd().format(dueDate)),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isOverdue ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant,
                        fontWeight: isOverdue ? FontWeight.bold : null,
                      ),
                    ),
                  if (hasReminder)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.notifications_outlined, size: 14, color: theme.colorScheme.onSurfaceVariant),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            DateFormat.yMMMd().add_Hm().format(reminderDate),
                            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (task != null && task.description.isNotEmpty) ...[
              const SizedBox(width: 4),
              Icon(Icons.notes, size: 14, color: theme.colorScheme.onSurfaceVariant),
            ],
            if (assignedTo != null) ...[
              const SizedBox(width: 4),
              _AssigneeAvatar(userId: assignedTo),
              const SizedBox(width: 6),
            ],
            if (task != null && task.isTeam && widget.canEdit)
              IconButton(
                tooltip: l10n.assignTask,
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                icon: Icon(Icons.person_add_alt_outlined, color: theme.colorScheme.onSurfaceVariant),
                onPressed: () => TaskAssignDialog.show(context, ref, _task!),
              ),
            if (task != null)
              IconButton(
                tooltip: l10n.taskOptions,
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                icon: Icon(Icons.tune, color: theme.colorScheme.onSurfaceVariant),
                onPressed: _openDialog,
              ),
          ],
        ),
      ),
    );
  }
}

/// Small avatar of the team member [userId] that shows the name of the member on hover
class _AssigneeAvatar extends ConsumerWidget {
  final int userId;

  const _AssigneeAvatar({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final members = ref.watch(teamInfoProvider).value?.members;
    final member = members?.where((member) => member.userId == userId).firstOrNull;
    // Members that left the team are only known as former members. Empty while the members are loaded
    final label = member?.userLabel ?? (members == null ? '' : l10n.formerTeamMember);
    final colors = memberColors((members ?? const <TeamMember>[]).map((member) => member.userId), [userId]);

    return Tooltip(
      message: label,
      child: MemberAvatar(label: label, color: colors[userId]!, radius: 10),
    );
  }
}
