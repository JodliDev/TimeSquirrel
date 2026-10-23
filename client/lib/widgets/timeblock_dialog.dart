import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/timeblocks_provider.dart';
import 'color_selection_widget.dart';
import 'project_dialog.dart';
import 'project_dropdown_form_field.dart';

class TimeblockDialog extends ConsumerStatefulWidget {
  final Timeblock? initialBlock;
  final DateTime? initialDate;
  final TimeOfDay? initialStartTime;
  final bool isException;

  const TimeblockDialog({
    super.key,
    this.initialBlock,
    this.initialDate,
    this.initialStartTime,
    this.isException = false,
  });

  static Future<void> show(BuildContext context, {
    Timeblock? initialBlock,
    DateTime? initialDate,
    TimeOfDay? initialStartTime,
  }) async {
    bool isException = false;
    if (initialBlock != null && initialBlock.recurrence != recurrenceNone) {
      final l10n = AppLocalizations.of(context)!;
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.editRecurringTimeblock),
          content: Text(l10n.editRecurringQuestion),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.allOccurrences),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.onlyThisDay),
            ),
          ],
        ),
      );
      if (choice == null) {
        return;
      }
      isException = choice;
    }

    if (!context.mounted) return;

    return showDialog<void>(
      context: context,
      builder: (context) => TimeblockDialog(
        initialBlock: initialBlock,
        initialDate: initialDate,
        initialStartTime: initialStartTime,
        isException: isException,
      ),
    );
  }

  @override
  ConsumerState<TimeblockDialog> createState() => _TimeblockDialogState();
}

class _TimeblockDialogState extends ConsumerState<TimeblockDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late DateTime _selectedDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;
  String _recurrence = recurrenceNone;
  DateTime? _endRecurrence;
  Color? _selectedColor;
  int? _selectedProjectId;
  bool _isCustomTitle = false;
  bool _isCustomColor = false;
  bool _showAdditionalOptions = false;

  @override
  void initState() {
    super.initState();
    final block = widget.initialBlock;
    if (block != null) {
      _titleController = TextEditingController(text: block.title);
      _selectedDate = widget.initialDate ?? block.date;
      _startTime = widget.initialStartTime ??
          TimeOfDay(
            hour: block.startTime.hour,
            minute: block.startTime.minute,
          );
      _endTime = TimeOfDay(
        hour: block.endTime.hour,
        minute: block.endTime.minute,
      );
      _recurrence = widget.isException ? recurrenceNone : block.recurrence;
      _endRecurrence = widget.isException ? null : block.endRecurrence;
      _selectedColor = block.color;
      _selectedProjectId = block.projectId;
      _isCustomTitle = block.title.isNotEmpty;
      _isCustomColor = true;
      _showAdditionalOptions = false;
    } else {
      _titleController = TextEditingController();
      _selectedDate = widget.initialDate ?? DateTime.now();
      final start = widget.initialStartTime ?? const TimeOfDay(hour: 9, minute: 0);
      _startTime = start;
      _endTime = _defaultEndTime(start);
      _recurrence = recurrenceNone;
      _selectedColor = null;
      _selectedProjectId = null;
      _isCustomTitle = false;
      _isCustomColor = false;
      _showAdditionalOptions = false;
    }
  }

  /// One hour after [start], but never past midnight.
  static TimeOfDay _defaultEndTime(TimeOfDay start) {
    final startDateTime = DateTime(2026, 1, 1, start.hour, start.minute);
    final range = clampToSingleDay(startDateTime, startDateTime.add(const Duration(hours: 1)));
    return TimeOfDay.fromDateTime(range.end);
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _addNewProject() async {
    final newProject = await ProjectDialog.show(context);
    if (newProject != null && mounted) {
      setState(() {
        _selectedProjectId = newProject.id;
        if (!_isCustomTitle) {
          _titleController.text = newProject.name;
        }
        if (!_isCustomColor) {
          _selectedColor = newProject.color;
        }
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }

  Future<void> _pickEndRecurrence() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endRecurrence ?? _selectedDate,
      firstDate: normalizeDate(_selectedDate),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _endRecurrence = picked;
      });
    }
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked != null) {
      setState(() {
        _startTime = picked;
        // Automatically adjust end time if it is before start time
        final startMinutes = picked.hour * 60 + picked.minute;
        final endMinutes = _endTime.hour * 60 + _endTime.minute;
        if (endMinutes <= startMinutes) {
          _endTime = _defaultEndTime(picked);
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );
    if (picked != null) {
      setState(() {
        _endTime = picked;
      });
    }
  }

  Future<void> _save(List<Project> projects) async {
    if (!_formKey.currentState!.validate()) return;

    final startMinutes = _startTime.hour * 60 + _startTime.minute;
    final endMinutes = _endTime.hour * 60 + _endTime.minute;

    final l10n = AppLocalizations.of(context)!;

    if (endMinutes <= startMinutes) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.endTimeMustBeAfterStartTime),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final endRecurrence = _recurrence == recurrenceNone || _endRecurrence == null
        ? null
        : normalizeDate(_endRecurrence!);
    if (endRecurrence != null && endRecurrence.isBefore(normalizeDate(_selectedDate))) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.endRecurrenceBeforeDate),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final startDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _startTime.hour,
      _startTime.minute,
    );
    final endDateTime = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _endTime.hour,
      _endTime.minute,
    );

    final selectedProject = projects.where((p) => p.id == _selectedProjectId).firstOrNull;

    if (selectedProject == null) {
      return;
    }
    String title;
    if (_titleController.text.trim().isNotEmpty) {
      title = _titleController.text.trim();
    } else {
      title = selectedProject.name;
    }

    final color = _selectedColor ?? selectedProject.color;

    final timeblockDb = getTimeblockDb(ref);

    if (widget.initialBlock != null) {
      if (widget.isException) {
        await timeblockDb.addTimeblock(
          title: title,
          date: normalizeDate(_selectedDate),
          startTime: startDateTime,
          endTime: endDateTime,
          recurrence: recurrenceNone,
          color: color,
          projectId: selectedProject.id,
          overrideFor: widget.initialBlock!.syncIdHash,
          overrideDeletion: false,
        );
      } else {
        final updated = widget.initialBlock!.copyWith(
          title: title,
          date: normalizeDate(_selectedDate),
          startTime: startDateTime,
          endTime: endDateTime,
          recurrence: _recurrence,
          endRecurrence: Value(endRecurrence),
          color: color,
          projectId: _selectedProjectId,
        );
        await timeblockDb.updateTimeblock(updated);
      }
    } else {
      await timeblockDb.addTimeblock(
        title: title,
        date: normalizeDate(_selectedDate),
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: _recurrence,
        endRecurrence: endRecurrence,
        color: color,
        projectId: selectedProject.id,
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteTimeblock),
        content: Text(l10n.deleteTimeblockConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && widget.initialBlock != null) {
      if (widget.isException) {
        final startDateTime = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          _startTime.hour,
          _startTime.minute,
        );
        final endDateTime = DateTime(
          _selectedDate.year,
          _selectedDate.month,
          _selectedDate.day,
          _endTime.hour,
          _endTime.minute,
        );
        await getTimeblockDb(ref).addTimeblock(
          title: widget.initialBlock!.title,
          date: _selectedDate,
          startTime: startDateTime,
          endTime: endDateTime,
          recurrence: recurrenceNone,
          color: widget.initialBlock!.color,
          projectId: widget.initialBlock!.projectId,
          overrideFor: widget.initialBlock!.syncIdHash,
          overrideDeletion: true,
        );
      } else {
        await getTimeblockDb(ref)
            .deleteEntry(widget.initialBlock!.id);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.initialBlock != null;
    final dateFormat = DateFormat.yMMMEd();
    final timeFormat = DateFormat.Hm();

    final dummyStartDate = DateTime(2026, 1, 1, _startTime.hour, _startTime.minute);
    final dummyEndDate = DateTime(2026, 1, 1, _endTime.hour, _endTime.minute);

    final projectsAsync = ref.watch(allProjectsProvider);
    final projects = projectsAsync.asData?.value ?? [];

    final selectedProject = projects.where((p) => p.id == _selectedProjectId).firstOrNull;

    return AlertDialog(
      title: Text(isEditing ? l10n.editTimeblock : l10n.addTimeblock),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.isException)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12.0),
                  child: Container(
                    padding: const EdgeInsets.all(12.0),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(8.0),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.addingExceptionForThisDay(DateFormat('yyyy-MM-dd').format(widget.initialBlock!.date)),
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ProjectDropdownFormField(
                value: _selectedProjectId,
                onAddNewProject: _addNewProject,
                onChanged: (val) {
                  setState(() {
                    _selectedProjectId = val;
                    final proj = projects.where((p) => p.id == val).firstOrNull;
                    if (proj != null) {
                      if (!_isCustomTitle) {
                        _titleController.text = proj.name;
                      }
                      if (!_isCustomColor) {
                        _selectedColor = proj.color;
                      }
                    }
                  });
                },
              ),
              if(!widget.isException) ...[
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today),
                  title: Text(l10n.date),
                  subtitle: Text(dateFormat.format(_selectedDate)),
                  trailing: const Icon(Icons.edit_calendar),
                  onTap: _pickDate,
                )
              ],
              const Divider(height: 1),
              Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.access_time),
                      title: Text(l10n.start),
                      subtitle: Text(timeFormat.format(dummyStartDate)),
                      onTap: _pickStartTime,
                    ),
                  ),
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.access_time_filled),
                      title: Text(l10n.end),
                      subtitle: Text(timeFormat.format(dummyEndDate)),
                      onTap: _pickEndTime,
                    ),
                  ),
                ],
              ),
              if (!widget.isException) ...[
                const Divider(height: 1),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _recurrence,
                  decoration: InputDecoration(
                    labelText: l10n.recurrence,
                    prefixIcon: const Icon(Icons.repeat),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: recurrenceNone,
                      child: Text(l10n.doesNotRepeat),
                    ),
                    DropdownMenuItem(
                      value: recurrenceDaily,
                      child: Text(l10n.repeatsDaily),
                    ),
                    DropdownMenuItem(
                      value: recurrenceWeekly,
                      child: Text(l10n.repeatsWeekly),
                    ),
                  ],
                  onChanged: (val) {
                    setState(() {
                      _recurrence = val ?? recurrenceNone;
                    });
                  },
                ),
                if (_recurrence != recurrenceNone)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_busy),
                    title: Text(l10n.endRecurrence),
                    subtitle: Text(_endRecurrence == null
                        ? l10n.noEndDate
                        : dateFormat.format(_endRecurrence!)),
                    trailing: _endRecurrence == null
                        ? const Icon(Icons.edit_calendar)
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              setState(() {
                                _endRecurrence = null;
                              });
                            },
                          ),
                    onTap: _pickEndRecurrence,
                  ),
              ],
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _showAdditionalOptions = !_showAdditionalOptions;
                    });
                  },
                  icon: Icon(_showAdditionalOptions
                      ? Icons.expand_less
                      : Icons.expand_more),
                  label: Text(l10n.additionalOptions),
                ),
              ),
              if (_showAdditionalOptions) ...[
                const Divider(height: 1),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _titleController,
                  decoration: InputDecoration(
                    labelText: l10n.overrideTitle,
                    hintText: l10n.titleHint,
                    prefixIcon: const Icon(Icons.title),
                  ),
                  onChanged: (val) {
                    _isCustomTitle = true;
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.overrideColor,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ColorSelectionWidget(
                  selectedColor: _selectedColor ?? selectedProject?.color,
                  onColorChanged: (color) {
                    setState(() {
                      _selectedColor = color;
                      _isCustomColor = true;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        if (isEditing)
          TextButton.icon(
            onPressed: _delete,
            icon: const Icon(Icons.delete, color: Colors.red),
            label: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () => _save(projects),
          child: Text(isEditing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}
