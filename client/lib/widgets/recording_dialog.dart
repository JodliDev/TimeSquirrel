import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/widgets/payment_form_field.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../wall_time.dart';
import '../providers/recordings_provider.dart';
import 'time_range_dialog.dart';
import 'team_permission.dart';

/// Edits [recording] or, if it is null, adds a new recording starting at [initialDateTime].
class RecordingDialog extends ConsumerStatefulWidget {
  final Recording? recording;
  final DateTime? initialDateTime;

  const RecordingDialog({
    super.key,
    this.recording,
    this.initialDateTime,
  });

  static Future<void> show(BuildContext context, Recording recording) {
    return showDialog<void>(
      context: context,
      builder: (context) => RecordingDialog(recording: recording),
    );
  }

  /// Opens the dialog to add a new (finished) recording starting at [start]
  static Future<void> showAdd(BuildContext context, DateTime start) {
    return showDialog<void>(
      context: context,
      builder: (context) => RecordingDialog(initialDateTime: start),
    );
  }

  @override
  ConsumerState<RecordingDialog> createState() => _RecordingDialogState();
}

class _RecordingDialogState extends ConsumerState<RecordingDialog> with TimeRangeDialogMixin {
  /// True as long as the recording is still running and no end time was picked
  late bool _isOpen;
  String _paymentType = paymentTypeNone;
  int? _payment;

  @override
  void onProjectChange(Project project) {
    _paymentType = project.defaultPaymentType;
    _payment = project.defaultPayment;
  }

  @override
  void initState() {
    super.initState();
    final recording = widget.recording;
    if (recording == null) {
      final start = widget.initialDateTime ?? clock.now();
      selectedDate = normalizeDate(start);
      startTime = WallTime.fromDateTime(start);
      endTime = adjustedEndTime(startTime);
      _isOpen = false;
      return;
    }
    description = recording.description ?? '';
    selectedDate = recording.date;
    startTime = recording.startTime;
    endTime = recording.endTime ?? WallTime.now();
    selectedProjectHashId = recording.projectHashId;
    _isOpen = recording.endTime == null;
    _paymentType = recording.paymentType;
    _payment = recording.payment;
  }

  @override
  void onEndTimePicked() {
    _isOpen = false;
  }

  void _onChangedPayment(String type, int? payment) {
    _paymentType = type;
    _payment = payment;
  }

  Future<void> _save() async {
    if (!validateTimeRange(checkEnd: !_isOpen)) return;

    final recording = widget.recording;
    if (combineWithDate(startTime).isAfter(clock.now())) {
      showError(AppLocalizations.of(context)!.startTimeMustNotBeInFuture);
      return;
    }

    // New recordings are created, personal recordings may be moved into the team
    if ((recording == null || !recording.isTeam) &&
        !await ensureCanCreate(context, ref, projectHashId: selectedProjectHashId!, table: recordingsTable)) {
      return;
    }
    if (!mounted) return;

    if (recording == null) {
      await getRecordingDb(ref).insertRecording(RecordingsCompanion.insert(
        projectHashId: selectedProjectHashId!,
        description: Value(description),
        date: normalizeDate(selectedDate),
        startTime: startTime,
        endTime: Value(endTime),
        paymentType: Value(_paymentType),
        payment: Value(_payment)
      ));
      if (mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    if (!await ensureCanEdit(context, ref, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) return;
    await getRecordingDb(ref).updateRecording(recording.copyWith(
      projectHashId: selectedProjectHashId,
      description: Value(description),
      date: normalizeDate(selectedDate),
      startTime: startTime,
      endTime: Value(_isOpen ? null : endTime),
      paymentType: _paymentType,
      payment: Value(_payment)
    ));

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final recording = widget.recording!;
    if (!await ensureCanEdit(context, ref, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) return;
    if (!mounted || !await confirmDelete(l10n.deleteRecording, l10n.deleteRecordingConfirmation)) return;

    await getRecordingDb(ref).deleteEntry(widget.recording!.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final isEditing = widget.recording != null;
    return buildDialog(
      title: isEditing ? l10n.editRecording : l10n.addRecording,
      onSave: _save,
      onDelete: isEditing ? _delete : null,
      isEditing: isEditing,
      children: [
        buildProjectField(createTable: recordingsTable),
        const SizedBox(height: 8),
        buildDescriptionField(),
        // An open recording always belongs to the current day
        if (widget.recording?.endTime != null || !isEditing) ...[
          const SizedBox(height: 16),
          buildDateTile(),
        ],
        const Divider(height: 1),
        buildTimeRow(endText: _isOpen ? l10n.recordingRunning : null),
        PaymentFormField(
          initialValue: (_paymentType, _payment),
          onChanged: _onChangedPayment,
        ),
      ],
    );
  }
}
