import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/widgets/pro_feature.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/share_permissions_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/tasks_provider.dart';
import '../task_reminders/reminder_permission.dart';
import '../database/task/task_priority.dart';
import 'delete_confirmation_dialog.dart';
import 'markdown_checklist.dart';
import 'markdown_text.dart';
import 'share_dialog.dart';
import 'markdown_toolbar.dart';
import 'task_tags_field.dart';
import 'team_permission.dart';

/// Adds a Task entry to the project [projectHashId], or edits (and deletes) [initialTask].
/// Screens narrower than [fullscreenBreakpoint] (phones) get a full screen dialog, others a dialog that grows with the
/// description. The description takes the space that is left, so the dialog works for short and long descriptions.
///
/// With [embedded], only the fields and the button for saving [initialTask] are shown, to be placed in a page instead of
/// a dialog (e.g. the page of a share link of a task, which can not delete it). Saving does not close anything then.
class TaskDialog extends ConsumerStatefulWidget {
  /// Width below which the dialog covers the whole screen (the compact window size class of Material)
  static const fullscreenBreakpoint = 600.0;

  final String projectHashId;
  final Task? initialTask;
  final bool embedded;

  const TaskDialog({
    super.key,
    required this.projectHashId,
    this.initialTask,
    this.embedded = false,
  }) : assert(!embedded || initialTask != null, 'Only existing tasks can be embedded');

  static Future<void> show(
    BuildContext context, {
    required String projectHashId,
    Task? initialTask,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => TaskDialog(projectHashId: projectHashId, initialTask: initialTask),
    );
  }

  @override
  ConsumerState<TaskDialog> createState() => _TaskDialogState();
}

class _TaskDialogState extends ConsumerState<TaskDialog> {
  static const _dialogWidth = 640.0;

  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(text: widget.initialTask?.title);
  late final _descriptionController = TextEditingController(text: widget.initialTask?.description);
  late DateTime? _beginDate = widget.initialTask?.beginDate;
  late DateTime? _dueDate = widget.initialTask?.dueDate;
  late DateTime? _reminderDate = widget.initialTask?.reminderDate;
  /// CalDav priority (see [TaskPriority]). Kept as it is unless another level is selected
  late int _priority = widget.initialTask?.priority ?? 0;
  late List<String> _tags = widget.initialTask?.tags ?? const [];
  /// The description is shown rendered (as Markdown) instead of the text field.
  /// Existing descriptions are opened to be read, new ones to be written
  late bool _isPreview = widget.initialTask?.description.isNotEmpty ?? false;
  final _tagController = TextEditingController();
  final _tagFocusNode = FocusNode();
  final _descriptionFocusNode = FocusNode();
  bool _isSaving = false;

  /// Tags used in the project, suggested when adding tags
  Set<String> get _tagSuggestions => {
    for (final task in ref.read(tasksForProjectProvider(widget.projectHashId)).asData?.value ?? const <Task>[])
      ...task.tags,
  };

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _tagController.dispose();
    _tagFocusNode.dispose();
    _descriptionFocusNode.dispose();
    super.dispose();
  }

  /// Shows a date picker starting at [initial] (or today) that offers the days from [first] (or today, or [initial]
  /// if it is earlier) until [last]. Returns the picked day, or null if the picker was cancelled.
  Future<DateTime?> _pickDate({DateTime? initial, DateTime? first, DateTime? last}) async {
    final today = normalizeDate(clock.now());
    last ??= DateTime(2035);
    first ??= initial != null && initial.isBefore(today) ? initial : today;
    if (first.isAfter(last)) first = last;
    var initialDate = initial ?? today;
    if (initialDate.isBefore(first)) initialDate = first;
    if (initialDate.isAfter(last)) initialDate = last;
    final picked = await showDatePicker(context: context, initialDate: initialDate, firstDate: first, lastDate: last);
    return picked == null ? null : normalizeDate(picked);
  }

  /// The begin date cannot be after the due date
  Future<void> _pickBeginDate() async {
    final picked = await _pickDate(initial: _beginDate, last: _dueDate);
    if (picked != null) setState(() => _beginDate = picked);
  }

  /// Picks the day and then the time of the reminder.
  /// Starts at the current reminder, or at 9:00 on the due date or begin date, or at the next full hour
  Future<void> _pickReminder() async {
    final now = clock.now();
    final today = normalizeDate(now);
    final day = _dueDate ?? _beginDate;
    final initial = _reminderDate ??
        (day != null && day.isAfter(today) ? day.add(const Duration(hours: 9)) : DateTime(now.year, now.month, now.day, now.hour + 1));
    final pickedDay = await _pickDate(initial: normalizeDate(initial));
    if (pickedDay == null || !mounted) return;
    final pickedTime = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (pickedTime == null) return;
    setState(() => _reminderDate = combineDateAndTime(pickedDay, pickedTime));
  }

  /// The due date cannot be before the begin date
  Future<void> _pickDueDate() async {
    final today = normalizeDate(clock.now());
    final initial = _dueDate;
    final first = _beginDate ?? (initial != null && initial.isBefore(today) ? initial : today);
    final picked = await _pickDate(initial: initial, first: first);
    if (picked != null) setState(() => _dueDate = picked);
  }

  /// Ignored while it is already saving, so a double click does not add the task twice
  Future<void> _save() async {
    if (_isSaving) return;
    _isSaving = true;
    try {
      await _validateAndSave();
    } finally {
      _isSaving = false;
    }
  }

  Future<void> _validateAndSave() async {
    if (!_formKey.currentState!.validate()) return;

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    // A tag that was typed but not added yet is still added
    final tags = TaskTagsField.addTag(_tags, _tagController.text, _tagSuggestions);
    final taskDb = getTaskDb(ref);

    final initialTask = widget.initialTask;
    // iOS discards notifications that are scheduled before the permission was granted
    if (_reminderDate != null && _reminderDate != initialTask?.reminderDate) {
      await ref.read(taskReminderPermissionProvider)();
      if (!mounted) return;
    }
    if (initialTask != null && !await ensureCanEdit(context, ref, table: tasksTable, isTeam: initialTask.isTeam, userId: initialTask.userId)) {
      return;
    }
    if (initialTask == null && !await ensureCanCreate(context, ref, projectHashId: widget.projectHashId, table: tasksTable)) {
      return;
    }
    if (initialTask != null) {
      await taskDb.updateTask(widget.initialTask!.copyWith(
        title: title,
        description: description,
        beginDate: Value(_beginDate),
        dueDate: Value(_dueDate),
        reminderDate: Value(_reminderDate),
        priority: _priority,
        tags: tags,
      ));
    } else {
      await taskDb.addTask(
        title: title,
        description: description,
        beginDate: _beginDate,
        dueDate: _dueDate,
        reminderDate: _reminderDate,
        priority: _priority,
        tags: tags,
        projectHashId: widget.projectHashId,
      );
    }
    if (!mounted) return;
    if (widget.embedded) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.taskSaved)));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final task = widget.initialTask!;
    if (!(ref.read(sharePermissionsProvider)?.canDelete ?? true)) return;
    if (!await ensureCanEdit(context, ref, table: tasksTable, isTeam: task.isTeam, userId: task.userId)) return;
    if (!mounted) return;
    if (!await confirmDelete(context, title: l10n.deleteTask, message: l10n.deleteTaskConfirmation)) return;

    await getTaskDb(ref).deleteEntry(task.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Whether the task can be saved. Only an opened share link can forbid it (see [sharePermissionsProvider]),
  /// team permissions are checked when saving
  bool _canSave(bool isEditing) {
    final share = ref.watch(sharePermissionsProvider);
    return share == null || (isEditing ? share.canEdit : share.canCreate);
  }

  /// Whether the task can be deleted (see [_canSave])
  bool get _canDelete => ref.watch(sharePermissionsProvider)?.canDelete ?? true;

  /// The fields only show the task (e.g. a read-only share link of a task): only set values are shown, nothing can be
  /// entered or picked, and the description is only shown rendered
  bool get _isReadOnly => widget.embedded && !_canSave(true);

  /// Opens the share links of the task (see [ShareDialog]). Null if the task can not be shared: only existing personal
  /// tasks with the sync, and not inside a share link
  VoidCallback? get _share {
    final task = widget.initialTask;
    if (task == null || ref.watch(sharePermissionsProvider) != null) return null;
    if (!ShareDialog.canShare(isTeam: task.isTeam, syncState: ref.watch(syncStateProvider).value)) return null;
    return () => ShareDialog.showForTask(context, task);
  }

  Widget _buildShareButton(AppLocalizations l10n, VoidCallback share) => IconButton(
        onPressed: share,
        tooltip: l10n.shareTask,
        icon: const Icon(Icons.share_outlined),
      );

  /// Keeps a CalDav priority (e.g. 3) unless a different level is selected
  void _setPriority(TaskPriority level) {
    if (level != TaskPriority.of(_priority)) setState(() => _priority = level.value);
  }

  /// A chip of an optional value: shows [label] (the name of the field, or its value if [isSet]) and opens its picker
  /// with [onPressed]. A set value can be removed with [onClear].
  Widget _buildValueChip({
    required IconData icon,
    Color? iconColor,
    required String label,
    required String fieldName,
    required bool isSet,
    required VoidCallback onPressed,
    VoidCallback? onClear,
    String? clearTooltip,
  }) {
    final isReadOnly = _isReadOnly;
    return InputChip(
      avatar: Icon(icon, color: iconColor),
      label: Text(label),
      tooltip: isSet ? fieldName : null,
      onPressed: isReadOnly ? null : onPressed,
      onDeleted: isSet && !isReadOnly ? onClear : null,
      deleteButtonTooltipMessage: clearTooltip,
    );
  }

  Widget _buildPriorityChip(AppLocalizations l10n) {
    final level = TaskPriority.of(_priority);
    if (_isReadOnly) {
      return _buildValueChip(
        icon: Icons.flag,
        iconColor: level.getColor(),
        label: l10n.taskPriorityLevel(level.label(l10n)),
        fieldName: l10n.taskPriority,
        isSet: true,
        onPressed: () {},
      );
    }
    return MenuAnchor(
      menuChildren: [
        for (final option in TaskPriority.values)
          MenuItemButton(
            leadingIcon: Icon(option == TaskPriority.none ? Icons.outlined_flag : Icons.flag, color: option.getColor()),
            onPressed: () => _setPriority(option),
            child: Text(option.label(l10n)),
          ),
      ],
      builder: (context, controller, _) => _buildValueChip(
        icon: level == TaskPriority.none ? Icons.outlined_flag : Icons.flag,
        iconColor: level.getColor(),
        label: level == TaskPriority.none ? l10n.taskPriority : l10n.taskPriorityLevel(level.label(l10n)),
        fieldName: l10n.taskPriority,
        isSet: level != TaskPriority.none,
        onPressed: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }

  /// Title, the chips of priority, dates and reminder, and the tags: everything above the description
  List<Widget> _buildHeader(AppLocalizations l10n, {required bool isEditing, required bool isTeam}) {
    final isReadOnly = _isReadOnly;
    return [
      TextFormField(
        controller: _titleController,
        readOnly: isReadOnly,
        // An existing task is opened to be read as well, so the keyboard does not cover its description
        autofocus: !isEditing,
        decoration: InputDecoration(
          labelText: l10n.taskTitle,
          prefixIcon: const Icon(Icons.check_box_outlined),
        ),
        validator: (val) {
          if (val == null || val.trim().isEmpty) {
            return l10n.pleaseEnterTitle;
          }
          return null;
        },
        onFieldSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (!isReadOnly || TaskPriority.of(_priority) != TaskPriority.none) _buildPriorityChip(l10n),
          if (!isReadOnly || _beginDate != null) _buildValueChip(
            icon: Icons.event_available,
            label: _beginDate == null ? l10n.taskBeginDate : l10n.taskBeginsOn(DateFormat.yMMMEd().format(_beginDate!)),
            fieldName: l10n.taskBeginDate,
            isSet: _beginDate != null,
            onPressed: _pickBeginDate,
            onClear: () => setState(() => _beginDate = null),
            clearTooltip: l10n.clearTaskBeginDate,
          ),
          if (!isReadOnly || _dueDate != null) _buildValueChip(
            icon: Icons.event,
            label: _dueDate == null ? l10n.taskDueDate : l10n.taskDueOn(DateFormat.yMMMEd().format(_dueDate!)),
            fieldName: l10n.taskDueDate,
            isSet: _dueDate != null,
            onPressed: _pickDueDate,
            onClear: () => setState(() => _dueDate = null),
            clearTooltip: l10n.clearTaskDueDate,
          ),
          // Team tasks are shared with all members, so they have no reminders. Neither have tasks of a share link
          if (!isTeam && ref.watch(sharePermissionsProvider) == null)
            ProFeature(
              child: _buildValueChip(
                icon: Icons.notifications_outlined,
                label: _reminderDate == null ? l10n.taskReminder : DateFormat.yMMMEd().add_Hm().format(_reminderDate!),
                fieldName: l10n.taskReminder,
                isSet: _reminderDate != null,
                onPressed: _pickReminder,
                onClear: () => setState(() => _reminderDate = null),
                clearTooltip: l10n.clearTaskReminder,
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (!isReadOnly)
        TaskTagsField(
          tags: _tags,
          suggestions: _tagSuggestions,
          controller: _tagController,
          focusNode: _tagFocusNode,
          onChanged: (tags) => setState(() => _tags = tags),
        )
      else if (_tags.isNotEmpty)
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in _tags) Chip(avatar: const Icon(Icons.sell_outlined), label: Text(tag)),
          ],
        ),
    ];
  }

  /// Switches to the text field of the description and focuses it
  void _editDescription() {
    if (_isPreview) {
      setState(() => _isPreview = false);
      // The text field only exists after the next build
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _descriptionFocusNode.requestFocus();
      });
    } else {
      _descriptionFocusNode.requestFocus();
    }
  }

  /// Checks or unchecks an item of the checklist in the preview. Like every other change, it is saved with the task
  void _toggleChecklistItem(int index) {
    final toggled = MarkdownChecklist.toggle(_descriptionController.text, index);
    if (toggled == null) return;
    setState(() => _descriptionController.value = _descriptionController.value.copyWith(text: toggled));
  }

  void _previewDescription() {
    _descriptionFocusNode.unfocus();
    setState(() => _isPreview = true);
  }

  /// The toggle between writing and the preview (and the toolbar while writing), above the text field or the rendered
  /// Markdown. Both grow with the text, so the whole dialog scrolls and long descriptions can be read in one piece.
  ///
  /// Switching between both keeps everything in place: the toolbar keeps its space in the preview, and the preview is
  /// as high as the text field (with a helper text below it as well) unless its content needs more space.
  Widget _buildDescription(AppLocalizations l10n) {
    if (_isReadOnly) return _buildDescriptionPreview(l10n);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Visibility(
                visible: !_isPreview,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MarkdownToolbar(controller: _descriptionController, focusNode: _descriptionFocusNode),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _buildDescriptionToggle(l10n),
          ],
        ),
        const SizedBox(height: 4),
        if (_isPreview) _buildDescriptionPreview(l10n) else _buildDescriptionField(l10n),
      ],
    );
  }

  /// Only icons on phones, so the toolbar next to it has enough space
  Widget _buildDescriptionToggle(AppLocalizations l10n) {
    final isNarrow = MediaQuery.sizeOf(context).width < TaskDialog.fullscreenBreakpoint;
    ButtonSegment<bool> segment(bool value, IconData icon, String label) => ButtonSegment(
      value: value,
      icon: Icon(icon),
      label: isNarrow ? null : Text(label),
      tooltip: isNarrow ? label : null,
    );
    return SegmentedButton<bool>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        segment(false, Icons.edit_outlined, l10n.markdownWrite),
        segment(true, Icons.visibility_outlined, l10n.markdownPreview),
      ],
      selected: {_isPreview},
      onSelectionChanged: (selection) => selection.single ? _previewDescription() : _editDescription(),
    );
  }

  static const _descriptionMinLines = 5;

  Widget _buildDescriptionField(AppLocalizations l10n) {
    return TextFormField(
      controller: _descriptionController,
      focusNode: _descriptionFocusNode,
      decoration: InputDecoration(
        labelText: l10n.taskDescription,
        helperText: l10n.taskDescriptionMarkdownHint,
        alignLabelWithHint: true,
      ),
      minLines: _descriptionMinLines,
      maxLines: null,
      inputFormatters: [MarkdownListContinuation()],
    );
  }

  /// Looks like the text field, and a double tap switches to the text field
  Widget _buildDescriptionPreview(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final description = _descriptionController.text;
    // The height of the empty text field: its minimum number of lines in its text style (bodyLarge in Material 3)
    final lineHeight = (TextPainter(
      text: TextSpan(text: ' ', style: theme.textTheme.bodyLarge),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout()).preferredLineHeight;
    final isReadOnly = _isReadOnly;
    final canToggleItems = _canSave(widget.initialTask != null);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: isReadOnly ? null : _editDescription,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: l10n.taskDescription,
          helperText: isReadOnly ? null : l10n.taskDescriptionDoubleTapToEdit,
          alignLabelWithHint: true,
        ),
        isEmpty: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: lineHeight * _descriptionMinLines),
          child: Align(
            alignment: AlignmentDirectional.topStart,
            child: description.trim().isEmpty
                ? Text(l10n.noTaskDescription, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant))
                : MarkdownText(description, onToggleItem: canToggleItems ? _toggleChecklistItem : null),
          ),
        ),
      ),
    );
  }

  /// Phones: the whole screen, with the description filling the space below the other fields
  Widget _buildFullscreen(AppLocalizations l10n, {required bool isEditing, required bool isTeam}) {
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          leading: CloseButton(onPressed: () => Navigator.of(context).pop()),
          title: Text(isEditing ? l10n.editTask : l10n.addTask),
          actions: [
            if (_share case final share?) _buildShareButton(l10n, share),
            if (isEditing && _canDelete)
              IconButton(
                onPressed: _delete,
                tooltip: l10n.delete,
                icon: const Icon(Icons.delete, color: Colors.red),
              ),
            if (_canSave(isEditing))
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 4, end: 12),
                child: FilledButton(
                  onPressed: _save,
                  child: Text(isEditing ? l10n.save : l10n.add),
                ),
              ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                sliver: SliverList.list(children: _buildHeader(l10n, isEditing: isEditing, isTeam: isTeam)),
              ),
              SliverFillRemaining(
                hasScrollBody: false,
                child: Stack(
                  children: [
                    // The empty space below a short description belongs to it as well. This is behind the description,
                    // so the buttons above it do not wait for a double tap
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _isPreview ? null : _editDescription,
                        onDoubleTap: _isPreview ? _editDescription : null,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: _buildDescription(l10n),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Larger screens: a dialog that grows with the description up to the height of the screen, and then scrolls
  Widget _buildDialog(AppLocalizations l10n, {required bool isEditing, required bool isTeam}) {
    return AlertDialog(
      title: Text(isEditing ? l10n.editTask : l10n.addTask),
      content: SizedBox(
        width: _dialogWidth,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ..._buildHeader(l10n, isEditing: isEditing, isTeam: isTeam),
                const SizedBox(height: 16),
                _buildDescription(l10n),
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (isEditing && _canDelete)
          IconButton(
            onPressed: _delete,
            tooltip: l10n.delete,
            icon: const Icon(Icons.delete, color: Colors.red),
          ),
        if (_share case final share?) _buildShareButton(l10n, share),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(_canSave(isEditing) ? l10n.cancel : l10n.close),
        ),
        if (_canSave(isEditing))
          FilledButton(
            onPressed: _save,
            child: Text(isEditing ? l10n.save : l10n.add),
          ),
      ],
    );
  }

  /// The fields and buttons without a dialog (see [TaskDialog.embedded])
  Widget _buildEmbedded(AppLocalizations l10n, {required bool isTeam}) {
    final canSave = _canSave(true);
    return Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._buildHeader(l10n, isEditing: true, isTeam: isTeam),
          const SizedBox(height: 16),
          _buildDescription(l10n),
          if (canSave) ...[
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(onPressed: _save, child: Text(l10n.save)),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.initialTask != null;
    // Team tasks are shared with all members, so they have no reminders
    final isTeam = widget.initialTask?.isTeam ?? ref.watch(projectProvider(widget.projectHashId)).asData?.value?.isTeam ?? false;
    // Keeps the suggestions up to date
    ref.watch(tasksForProjectProvider(widget.projectHashId));

    if (widget.embedded) return _buildEmbedded(l10n, isTeam: isTeam);
    return MediaQuery.sizeOf(context).width < TaskDialog.fullscreenBreakpoint
        ? _buildFullscreen(l10n, isEditing: isEditing, isTeam: isTeam)
        : _buildDialog(l10n, isEditing: isEditing, isTeam: isTeam);
  }
}
