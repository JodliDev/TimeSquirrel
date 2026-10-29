import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/timeblocks_provider.dart';
import 'time_range_dialog.dart';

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

class _TimeblockDialogState extends ConsumerState<TimeblockDialog> with TimeRangeDialogMixin {
  late TextEditingController _descriptionController;
  String _recurrence = recurrenceNone;
  DateTime? _endRecurrence;

  @override
  void initState() {
    super.initState();
    final block = widget.initialBlock;
    if (block != null) {
      _descriptionController = TextEditingController(text: block.description);
      selectedDate = widget.initialDate ?? block.date;
      startTime = widget.initialStartTime ??
          TimeOfDay(
            hour: block.startTime.hour,
            minute: block.startTime.minute,
          );
      endTime = TimeOfDay(
        hour: block.endTime.hour,
        minute: block.endTime.minute,
      );
      _recurrence = widget.isException ? recurrenceNone : block.recurrence;
      _endRecurrence = widget.isException ? null : block.endRecurrence;
      selectedProjectId = block.projectId;
    } else {
      _descriptionController = TextEditingController();
      selectedDate = widget.initialDate ?? DateTime.now();
      final start = widget.initialStartTime ?? const TimeOfDay(hour: 9, minute: 0);
      startTime = start;
      endTime = adjustedEndTime(start);
      _recurrence = recurrenceNone;
      selectedProjectId = null;
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickEndRecurrence() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endRecurrence ?? selectedDate,
      firstDate: normalizeDate(selectedDate),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _endRecurrence = picked;
      });
    }
  }

  Future<void> _save() async {
    if (!validateTimeRange()) return;

    final endRecurrence = _recurrence == recurrenceNone || _endRecurrence == null
        ? null
        : normalizeDate(_endRecurrence!);
    if (endRecurrence != null && endRecurrence.isBefore(normalizeDate(selectedDate))) {
      showError(AppLocalizations.of(context)!.endRecurrenceBeforeDate);
      return;
    }

    final startDateTime = combineWithDate(startTime);
    final endDateTime = combineWithDate(endTime);

    String? description;
    if (_descriptionController.text.trim().isNotEmpty) {
      description = _descriptionController.text.trim();
    }

    final timeblockDb = getTimeblockDb(ref);

    if (widget.initialBlock != null) {
      if (widget.isException) {
        await timeblockDb.addTimeblock(
          description: description,
          date: normalizeDate(selectedDate),
          startTime: startDateTime,
          endTime: endDateTime,
          recurrence: recurrenceNone,
          projectId: selectedProjectId!,
          overrideFor: widget.initialBlock!.syncIdHash,
          overrideDeletion: false,
        );
      } else {
        final updated = widget.initialBlock!.copyWith(
          description: Value(description),
          date: normalizeDate(selectedDate),
          startTime: startDateTime,
          endTime: endDateTime,
          recurrence: _recurrence,
          endRecurrence: Value(endRecurrence),
          projectId: selectedProjectId,
        );
        await timeblockDb.updateTimeblock(updated);
      }
    } else {
      await timeblockDb.addTimeblock(
        description: description,
        date: normalizeDate(selectedDate),
        startTime: startDateTime,
        endTime: endDateTime,
        recurrence: _recurrence,
        endRecurrence: endRecurrence,
        projectId: selectedProjectId!,
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await confirmDelete(l10n.deleteTimeblock, l10n.deleteTimeblockConfirmation);

    if (confirmed && widget.initialBlock != null) {
      if (widget.isException) {
        await getTimeblockDb(ref).addTimeblock(
          description: widget.initialBlock!.description,
          date: selectedDate,
          startTime: combineWithDate(startTime),
          endTime: combineWithDate(endTime),
          recurrence: recurrenceNone,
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

    return buildDialog(
      title: isEditing ? l10n.editTimeblock : l10n.addTimeblock,
      isEditing: isEditing,
      onSave: _save,
      onDelete: isEditing ? _delete : null,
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
        buildProjectField(),
        const SizedBox(height: 8),
        TextFormField(
          controller: _descriptionController,
          decoration: InputDecoration(
            labelText: l10n.timeblockDescription,
            hintText: l10n.titleHint,
            prefixIcon: const Icon(Icons.title),
          ),
        ),
        if(!widget.isException) ...[
          const SizedBox(height: 16),
          buildDateTile(),
        ],
        const Divider(height: 1),
        buildTimeRow(),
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
      ],
    );
  }
}
