import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:intl/intl.dart';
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
  /// Only edited for existing recordings. Kept sorted by start time
  List<RecordingBreak> _breaks = const [];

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
    _breaks = recording.breaks;
  }

  @override
  void onEndTimePicked() {
    _isOpen = false;
  }

  /// Lets the user pick the start and end of a break, starting with [initial]. Null if it was canceled or invalid
  Future<RecordingBreak?> _pickBreak(RecordingBreak initial) async {
    clearError();
    final start = await showTimePicker(context: context, initialTime: initial.start.toTimeOfDay());
    if (start == null || !mounted) return null;
    final end = await showTimePicker(context: context, initialTime: initial.end.toTimeOfDay());
    if (end == null || !mounted) return null;
    final picked = RecordingBreak(start: WallTime.fromTimeOfDay(start), end: WallTime.fromTimeOfDay(end));
    if (!picked.end.isAfter(picked.start)) {
      showError(AppLocalizations.of(context)!.endTimeMustBeAfterStartTime);
      return null;
    }
    return picked;
  }

  Future<void> _addBreak() async {
    // Starts after the last break, by default in the middle of the remaining time
    final from = _breaks.isEmpty ? startTime : _breaks.last.end;
    final until = _isOpen ? WallTime.now() : endTime;
    final middle = until.isAfter(from) ? (from.inSeconds + until.inSeconds) ~/ 2 : from.inSeconds;
    final start = WallTime(hour: middle ~/ 3600, minute: middle % 3600 ~/ 60);
    final endSeconds = (start.inSeconds + 30 * 60).clamp(0, lastWallTime.inSeconds);
    final picked = await _pickBreak(RecordingBreak(
      start: start,
      end: WallTime(hour: endSeconds ~/ 3600, minute: endSeconds % 3600 ~/ 60),
    ));
    if (picked == null) return;
    setState(() => _breaks = [..._breaks, picked]..sort((a, b) => a.start.compareTo(b.start)));
  }

  Future<void> _editBreak(int index) async {
    final picked = await _pickBreak(_breaks[index]);
    if (picked == null) return;
    final breaks = [..._breaks];
    breaks[index] = picked;
    setState(() => _breaks = breaks..sort((a, b) => a.start.compareTo(b.start)));
  }

  void _deleteBreak(int index) {
    setState(() => _breaks = [..._breaks]..removeAt(index));
  }

  /// [_breaks] if they all lie within the recording, without overlaps. Otherwise shows an error and returns null
  List<RecordingBreak>? _validatedBreaks() {
    final l10n = AppLocalizations.of(context)!;
    final now = WallTime.now();
    final end = _isOpen ? now : endTime;
    for (final entry in _breaks) {
      if (_isOpen && entry.end.isAfter(now)) {
        showError(l10n.breakMustNotBeInFuture);
        return null;
      }
      if (entry.start.isBefore(startTime) || entry.end.isAfter(end)) {
        showError(l10n.breakMustBeWithinRecording);
        return null;
      }
    }
    return RecordingBreak.normalize(_breaks, startTime, end);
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
      final id = await getRecordingDb(ref).insertRecording(RecordingsCompanion.insert(
        projectHashId: selectedProjectHashId!,
        description: Value(description),
        date: normalizeDate(selectedDate),
        startTime: startTime,
        endTime: Value(endTime),
        paymentType: Value(_paymentType),
        payment: Value(_payment)
      ));
      await getRecordingDb(ref).addAutoBreak(id);
      if (mounted) {
        Navigator.of(context).pop();
      }
      return;
    }

    final breaks = _validatedBreaks();
    if (breaks == null) return;
    if (!await ensureCanEdit(context, ref, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) return;
    await getRecordingDb(ref).updateRecording(recording.copyWith(
      projectHashId: selectedProjectHashId,
      description: Value(description),
      date: normalizeDate(selectedDate),
      startTime: startTime,
      endTime: Value(_isOpen ? null : endTime),
      paymentType: _paymentType,
      payment: Value(_payment),
      breaks: breaks,
    ));
    // The recording was stopped in the dialog
    if (recording.endTime == null && !_isOpen) {
      await getRecordingDb(ref).addAutoBreak(recording.id);
    }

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
        if (isEditing) ...[
          const SizedBox(height: 8),
          const Divider(height: 1),
          _buildBreaks(l10n),
        ],
      ],
    );
  }

  Widget _buildBreaks(AppLocalizations l10n) {
    final timeFormat = DateFormat.Hm();
    String time(WallTime value) => timeFormat.format(value.onDate(selectedDate));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.breaks, style: const TextStyle(fontWeight: FontWeight.bold))),
            TextButton.icon(
              onPressed: _addBreak,
              icon: const Icon(Icons.add),
              label: Text(l10n.addBreak),
            ),
          ],
        ),
        if (_breaks.isEmpty)
          Text(l10n.noBreaks, style: Theme.of(context).textTheme.bodySmall),
        for (final (index, entry) in _breaks.indexed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.free_breakfast_outlined),
            title: Text('${time(entry.start)} – ${time(entry.end)}'),
            subtitle: Text(formatHours(l10n, entry.duration)),
            onTap: () => _editBreak(index),
            trailing: IconButton(
              tooltip: l10n.deleteBreak,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _deleteBreak(index),
            ),
          ),
      ],
    );
  }
}
