import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/widgets/pro_feature.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/tasks_provider.dart';
import '../database/task/task_priority.dart';
import 'task_tags_field.dart';
import 'team_permission.dart';

class TaskDialog extends ConsumerStatefulWidget {
  final String projectHashId;
  final Task? initialTask;

  const TaskDialog({
    super.key,
    required this.projectHashId,
    this.initialTask,
  });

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
  final _formKey = GlobalKey<FormState>();
  late final _titleController = TextEditingController(text: widget.initialTask?.title);
  late final _descriptionController = TextEditingController(text: widget.initialTask?.description);
  late DateTime? _beginDate = widget.initialTask?.beginDate;
  /// CalDav priority (see [TaskPriority]). Kept as it is unless another level is selected
  late int _priority = widget.initialTask?.priority ?? 0;
  late List<String> _tags = widget.initialTask?.tags ?? const [];
  final _tagController = TextEditingController();
  final _tagFocusNode = FocusNode();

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
    super.dispose();
  }

  Future<void> _pickBeginDate() async {
    final today = normalizeDate(clock.now());
    final initial = _beginDate ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(today) ? initial : today,
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _beginDate = normalizeDate(picked);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    // A tag that was typed but not added yet is still added
    final tags = TaskTagsField.addTag(_tags, _tagController.text, _tagSuggestions);
    final taskDb = getTaskDb(ref);

    final initialTask = widget.initialTask;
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
        priority: _priority,
        tags: tags,
      ));
    } else {
      await taskDb.addTask(
        title: title,
        description: description,
        beginDate: _beginDate,
        priority: _priority,
        tags: tags,
        projectHashId: widget.projectHashId,
      );
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.initialTask != null;
    // Keeps the suggestions up to date
    ref.watch(tasksForProjectProvider(widget.projectHashId));

    return AlertDialog(
      title: Text(isEditing ? l10n.editTask : l10n.addTask),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                autofocus: true,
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
              TextFormField(
                controller: _descriptionController,
                decoration: InputDecoration(
                  labelText: l10n.taskDescription,
                  prefixIcon: const Icon(Icons.notes),
                ),
                minLines: 1,
                maxLines: 4,
              ),
              const SizedBox(height: 12),
              ProFeature(
                iconAlignment: IconAlignment.end,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l10n.taskPriority, style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 4),
                    SegmentedButton<TaskPriority>(
                      showSelectedIcon: false,
                      segments: [
                        for (final level in TaskPriority.values)
                          ButtonSegment(
                            value: level,
                            label: Text(level.label(l10n), overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      selected: {TaskPriority.of(_priority)},
                      onSelectionChanged: (selection) {
                        final level = selection.single;
                        // A priority from CalDav (e.g. 3) is only replaced if a different level is selected
                        if (level != TaskPriority.of(_priority)) setState(() => _priority = level.value);
                      },
                    ),
                  ],
                )
              ),
              const SizedBox(height: 8),
              ProFeature(
                iconAlignment: IconAlignment.end,
                child: TaskTagsField(
                  tags: _tags,
                  suggestions: _tagSuggestions,
                  controller: _tagController,
                  focusNode: _tagFocusNode,
                  onChanged: (tags) => setState(() => _tags = tags),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_available),
                title: Text(l10n.taskBeginDate),
                subtitle: Text(_beginDate == null
                    ? l10n.noTaskBeginDate
                    : DateFormat.yMMMEd().format(_beginDate!)),
                trailing: _beginDate == null
                    ? const Icon(Icons.edit_calendar)
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: l10n.clearTaskBeginDate,
                        onPressed: () {
                          setState(() {
                            _beginDate = null;
                          });
                        },
                      ),
                onTap: _pickBeginDate,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isEditing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}
