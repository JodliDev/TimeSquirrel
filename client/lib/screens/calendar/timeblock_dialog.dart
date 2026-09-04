import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/timeblocks_provider.dart';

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

  static const List<Color> _presetColors = [
    Colors.blue,
    Colors.orange,
    Colors.green,
    Colors.purple,
    Colors.red,
    Colors.teal,
    Colors.amber,
  ];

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
      _selectedColor = _presetColors.first;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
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
        // Automatically adjust end time if it is before start time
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

  Future<void> _save() async {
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

    final title = _titleController.text.trim().isEmpty
        ? l10n.timeblock
        : _titleController.text.trim();

    final notifier = ref.read(timeblocksNotifierProvider);

    if (widget.initialBlock != null) {
      final updated = widget.initialBlock!.copyWith(
        title: title,
        date: normalizeDate(_selectedDate),
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: drift.Value(_recurrence),
        color: drift.Value(_selectedColor),
      );
      await notifier.updateTimeblock(updated);
    } else {
      await notifier.addTimeblock(
        title: title,
        date: _selectedDate,
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: _recurrence,
        color: _selectedColor,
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

    return AlertDialog(
      title: Text(isEditing ? l10n.editTimeblock : l10n.addTimeblock),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: l10n.titleDescription,
                  hintText: l10n.titleHint,
                  prefixIcon: const Icon(Icons.title),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return l10n.pleaseEnterTitle;
                  }
                  return null;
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
              const SizedBox(height: 16),
              Text(
                l10n.color,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _presetColors.map((color) {
                  final isSelected = _selectedColor?.toARGB32() == color.toARGB32();
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedColor = color;
                      });
                    },
                    child: CircleAvatar(
                      backgroundColor: color,
                      radius: 14,
                      child: isSelected
                          ? const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 16,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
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
          onPressed: _save,
          child: Text(isEditing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}
