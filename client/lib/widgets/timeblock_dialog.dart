import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/floating_notification/mobile/mobile_notifications.dart';
import 'package:time_squirrel_client/widgets/pro_feature.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../wall_time.dart';
import '../providers/timeblocks_provider.dart';
import 'time_range_dialog.dart';
import 'team_permission.dart';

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
  String _recurrence = recurrenceNone;
  DateTime? _endRecurrence;
  bool _hasFloatingNotification = false;

  @override
  void initState() {
    super.initState();
    final block = widget.initialBlock;
    if (block != null) {
      description = block.description ?? '';
      // Editing all occurrences keeps the first day of the timeblock, while an exception is for the shown day
      selectedDate = widget.isException ? widget.initialDate ?? block.date : block.date;
      startTime = WallTime.fromTimeOfDay(widget.initialStartTime ?? block.startTime);
      endTime = WallTime.fromTimeOfDay(block.endTime);
      _recurrence = widget.isException ? recurrenceNone : block.recurrence;
      _endRecurrence = widget.isException ? null : block.endRecurrence;
      selectedProjectHashId = block.projectHashId;
      _hasFloatingNotification = block.hasFloatingNotification;
    } else {
      selectedDate = widget.initialDate ?? clock.now();
      startTime = WallTime.fromTimeOfDay(widget.initialStartTime ?? const TimeOfDay(hour: 9, minute: 0));
      endTime = adjustedEndTime(startTime);
      _recurrence = recurrenceNone;
      selectedProjectHashId = null;
    }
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

    final timeblockDb = getTimeblockDb(ref);
    if (!await _canEditInitialBlock()) return;
    // New timeblocks and overrides are created, personal timeblocks may be moved into the team
    final initialBlock = widget.initialBlock;
    if ((initialBlock == null || widget.isException || !initialBlock.isTeam) &&
        (!mounted || !await ensureCanCreate(context, ref, projectHashId: selectedProjectHashId!, table: timeblocksTable))) {
      return;
    }

    if (widget.initialBlock != null) {
      if (widget.isException) {
        await timeblockDb.addTimeblock(
          description: description,
          date: normalizeDate(selectedDate),
          startTime: startTime.toTimeOfDay(),
          endTime: endTime.toTimeOfDay(),
          recurrence: recurrenceNone,
          projectHashId: selectedProjectHashId!,
          overrideFor: widget.initialBlock!.syncIdHash,
          hasFloatingNotification: _hasFloatingNotification,
        );
      } else {
        final updated = widget.initialBlock!.copyWith(
          description: Value(description),
          date: normalizeDate(selectedDate),
          startTime: startTime.toTimeOfDay(),
          endTime: endTime.toTimeOfDay(),
          recurrence: _recurrence,
          endRecurrence: Value(endRecurrence),
          projectHashId: selectedProjectHashId,
          hasFloatingNotification: _hasFloatingNotification,
        );
        await timeblockDb.updateTimeblock(updated);
      }
    } else {
      await timeblockDb.addTimeblock(
        description: description,
        date: normalizeDate(selectedDate),
        startTime: startTime.toTimeOfDay(),
        endTime: endTime.toTimeOfDay(),
        recurrence: _recurrence,
        endRecurrence: endRecurrence,
        projectHashId: selectedProjectHashId!,
        hasFloatingNotification: _hasFloatingNotification,
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Exceptions of an occurrence also change the recurring timeblock, so the permission is checked for it as well
  Future<bool> _canEditInitialBlock() async {
    final block = widget.initialBlock;
    return block == null || await ensureCanEdit(context, ref, table: timeblocksTable, isTeam: block.isTeam, userId: block.userId);
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await confirmDelete(l10n.deleteTimeblock, l10n.deleteTimeblockConfirmation);

    if (confirmed && widget.initialBlock != null && await _canEditInitialBlock()) {
      if (widget.isException) {
        await getTimeblockDb(ref).addExceptionDate(widget.initialBlock!, selectedDate);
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
    // Overrides replace the occurrence on their day, so their day and recurrence can not be changed
    final isOverride = widget.isException || widget.initialBlock?.overrideFor != null;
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
        buildProjectField(createTable: timeblocksTable),
        const SizedBox(height: 8),
        buildDescriptionField(hintText: l10n.titleHint),
        if (!isOverride) ...[
          const SizedBox(height: 16),
          buildDateTile(),
        ],
        const Divider(height: 1),
        buildTimeRow(),
        if (!isOverride) ...[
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
              DropdownMenuItem(
                value: recurrenceMonthly,
                child: Text(l10n.repeatsMonthly),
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
        const Divider(height: 1),
        ProFeature(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.picture_in_picture_alt),
            title: Text(l10n.showFloatingNotification),
            subtitle: Text(l10n.showFloatingNotificationDescription),
            value: _hasFloatingNotification,
            onChanged: (value) {
              setState(() {
                _hasFloatingNotification = value;
              });
              if (value) {
                requestFloatingNotificationPermission();
              }
            },
          ),
        ),
      ],
    );
  }
}
