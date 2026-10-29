import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/recordings_provider.dart';
import 'time_range_dialog.dart';

class RecordingDialog extends ConsumerStatefulWidget {
  final Recording recording;

  const RecordingDialog({
    super.key,
    required this.recording,
  });

  static Future<void> show(BuildContext context, Recording recording) {
    return showDialog<void>(
      context: context,
      builder: (context) => RecordingDialog(recording: recording),
    );
  }

  @override
  ConsumerState<RecordingDialog> createState() => _RecordingDialogState();
}

class _RecordingDialogState extends ConsumerState<RecordingDialog> with TimeRangeDialogMixin {
  /// True as long as the recording is still running and no end time was picked
  late bool _isOpen;

  @override
  void initState() {
    super.initState();
    final recording = widget.recording;
    descriptionController.text = recording.description ?? '';
    selectedDate = recording.date;
    startTime = TimeOfDay.fromDateTime(recording.startTime);
    endTime = TimeOfDay.fromDateTime(recording.endTime ?? DateTime.now());
    selectedProjectId = recording.projectId;
    _isOpen = recording.endTime == null;
  }

  @override
  void onEndTimePicked() {
    _isOpen = false;
  }

  Future<void> _save() async {
    if (!validateTimeRange(checkEnd: !_isOpen)) return;

    final recording = widget.recording;
    final startDateTime = combineWithDate(startTime, original: recording.startTime);
    final endDateTime = _isOpen ? null : combineWithDate(endTime, original: recording.endTime);

    if (startDateTime.isAfter(DateTime.now())) {
      showError(AppLocalizations.of(context)!.startTimeMustNotBeInFuture);
      return;
    }

    await getRecordingDb(ref).updateRecording(recording.copyWith(
      projectId: selectedProjectId,
      description: Value(description),
      date: normalizeDate(selectedDate),
      startTime: startDateTime,
      endTime: Value(endDateTime),
    ));

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    if (!await confirmDelete(l10n.deleteRecording, l10n.deleteRecordingConfirmation)) return;

    await getRecordingDb(ref).deleteEntry(widget.recording.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return buildDialog(
      title: l10n.editRecording,
      onSave: _save,
      onDelete: _delete,
      children: [
        buildProjectField(),
        const SizedBox(height: 8),
        buildDescriptionField(),
        // An open recording always belongs to the current day
        if (widget.recording.endTime != null) ...[
          const SizedBox(height: 16),
          buildDateTile(),
        ],
        const Divider(height: 1),
        buildTimeRow(endText: _isOpen ? l10n.recordingRunning : null),
      ],
    );
  }
}
