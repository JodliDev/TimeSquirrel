import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/projects_provider.dart';
import '../../providers/timeblocks_provider.dart';
import '../../widgets/color_selection_widget.dart';
import '../../widgets/project_dialog.dart';

class TimeblockDialog extends ConsumerStatefulWidget {
  final Timeblock? initialBlock;
  final DateTime? initialDate;
  final TimeOfDay? initialStartTime;

  const TimeblockDialog({
    super.key,
    this.initialBlock,
    this.initialDate,
    this.initialStartTime,
  });

  static Future<void> show(
    BuildContext context, {
    Timeblock? initialBlock,
    DateTime? initialDate,
    TimeOfDay? initialStartTime,
  }) {
    return showDialog<void>(
      context: context,
      builder: (context) => TimeblockDialog(
        initialBlock: initialBlock,
        initialDate: initialDate,
        initialStartTime: initialStartTime,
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
  String? _recurrence;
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
      _selectedDate = block.date;
      _startTime = TimeOfDay(
        hour: block.startTime.hour,
        minute: block.startTime.minute,
      );
      _endTime = TimeOfDay(
        hour: block.endTime.hour,
        minute: block.endTime.minute,
      );
      _recurrence = block.recurrence;
      _selectedColor = block.color;
      _selectedProjectId = block.projectId;
      _isCustomTitle = block.title.isNotEmpty;
      _isCustomColor = block.color != null;
      _showAdditionalOptions = false;
    } else {
      _titleController = TextEditingController();
      _selectedDate = widget.initialDate ?? DateTime.now();
      final start = widget.initialStartTime ?? const TimeOfDay(hour: 9, minute: 0);
      _startTime = start;
      _endTime = TimeOfDay(
        hour: (start.hour + 1) % 24,
        minute: start.minute,
      );
      _recurrence = null;
      _selectedColor = null;
      _selectedProjectId = null;
      _isCustomTitle = false;
      _isCustomColor = false;
      _showAdditionalOptions = false;
    }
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

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );
    if (picked != null) {
      setState(() {
        _startTime = picked;
        final startMinutes = picked.hour * 60 + picked.minute;
        final endMinutes = _endTime.hour * 60 + _endTime.minute;
        if (endMinutes <= startMinutes) {
          _endTime = TimeOfDay(
            hour: (picked.hour + 1) % 24,
            minute: picked.minute,
          );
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

    String title;
    if (_titleController.text.trim().isNotEmpty) {
      title = _titleController.text.trim();
    } else if (selectedProject != null) {
      title = selectedProject.name;
    } else {
      title = l10n.timeblock;
    }

    final color = _selectedColor ?? selectedProject?.color;

    final notifier = ref.read(timeblocksNotifierProvider);

    if (widget.initialBlock != null) {
      final updated = widget.initialBlock!.copyWith(
        title: title,
        date: normalizeDate(_selectedDate),
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: drift.Value(_recurrence),
        color: drift.Value(color),
        projectId: drift.Value(_selectedProjectId),
      );
      await notifier.updateTimeblock(updated);
    } else {
      await notifier.addTimeblock(
        title: title,
        date: _selectedDate,
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: _recurrence,
        color: color,
        projectId: _selectedProjectId,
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
      await ref
          .read(timeblocksNotifierProvider)
          .deleteTimeblock(widget.initialBlock!.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.initialBlock != null;
    final dateFormat = DateFormat('EEE, MMM d, yyyy');
    final timeFormat = DateFormat('hh:mm a');

    final dummyStartDate = DateTime(2026, 1, 1, _startTime.hour, _startTime.minute);
    final dummyEndDate = DateTime(2026, 1, 1, _endTime.hour, _endTime.minute);

    final projectsAsync = ref.watch(allProjectsProvider);
    final projects = projectsAsync.asData?.value ?? [];

    final hasSelectedItem =
        _selectedProjectId != null && projects.any((p) => p.id == _selectedProjectId);
    final selectedProject =
        projects.where((p) => p.id == _selectedProjectId).firstOrNull;

    return AlertDialog(
      title: Text(isEditing ? l10n.editTimeblock : l10n.addTimeblock),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<int?>(
                initialValue: _selectedProjectId,
                decoration: InputDecoration(
                  labelText: l10n.project,
                  hintText: l10n.selectProject,
                  prefixIcon: const Icon(Icons.work_outline),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: l10n.addProject,
                    onPressed: _addNewProject,
                  ),
                ),
                validator: (val) {
                  if (val == null || val == -1) {
                    return l10n.pleaseSelectProject;
                  }
                  return null;
                },
                items: [
                  if (_selectedProjectId != null && !hasSelectedItem)
                    DropdownMenuItem<int?>(
                      value: _selectedProjectId,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            backgroundColor: _selectedColor ?? Colors.grey,
                            radius: 8,
                          ),
                          const SizedBox(width: 8),
                          Text(_titleController.text.isNotEmpty
                              ? _titleController.text
                              : l10n.project),
                        ],
                      ),
                    ),
                  ...projects.map((p) => DropdownMenuItem<int?>(
                        value: p.id,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              backgroundColor: p.color,
                              radius: 8,
                            ),
                            const SizedBox(width: 8),
                            Text(p.name),
                          ],
                        ),
                      )),
                  DropdownMenuItem<int?>(
                    value: -1,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.add, size: 18),
                        const SizedBox(width: 8),
                        Text(l10n.addNewProject),
                      ],
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val == -1) {
                    _addNewProject();
                  } else {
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
                  }
                },
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today),
                title: Text(l10n.date),
                subtitle: Text(dateFormat.format(_selectedDate)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: _pickDate,
              ),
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
              const Divider(height: 1),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _recurrence,
                decoration: InputDecoration(
                  labelText: l10n.recurrence,
                  prefixIcon: const Icon(Icons.repeat),
                ),
                items: [
                  DropdownMenuItem(
                    value: null,
                    child: Text(l10n.doesNotRepeat),
                  ),
                  DropdownMenuItem(
                    value: 'daily',
                    child: Text(l10n.repeatsDaily),
                  ),
                  DropdownMenuItem(
                    value: 'weekly',
                    child: Text(l10n.repeatsWeekly),
                  ),
                ],
                onChanged: (val) {
                  setState(() {
                    _recurrence = val;
                  });
                },
              ),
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
