import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import 'project_dialog.dart';
import 'project_dropdown_form_field.dart';

/// Shared state and form fields of dialogs that edit an entry of a project
/// that takes place on a single day between a start and an end time.
mixin TimeRangeDialogMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final formKey = GlobalKey<FormState>();
  final descriptionController = TextEditingController();
  late DateTime selectedDate;
  late TimeOfDay startTime;
  late TimeOfDay endTime;
  int? selectedProjectId;

  static final _dateFormat = DateFormat.yMMMEd();
  static final _timeFormat = DateFormat.Hm();

  /// The end time used when the start time was changed to a value at or after [endTime].
  /// One hour after [start], but never past midnight.
  TimeOfDay adjustedEndTime(TimeOfDay start) {
    final startDateTime = DateTime(2026, 1, 1, start.hour, start.minute);
    final range = clampToSingleDay(startDateTime, startDateTime.add(const Duration(hours: 1)));
    return TimeOfDay.fromDateTime(range.end);
  }

  /// Called (inside [setState]) after the user picked a new [endTime].
  void onEndTimePicked() {}

  /// The trimmed text of [descriptionController], or null if it is empty.
  String? get description {
    final text = descriptionController.text.trim();
    return text.isEmpty ? null : text;
  }

  @override
  void dispose() {
    descriptionController.dispose();
    super.dispose();
  }

  static int _toMinutes(TimeOfDay time) => time.hour * 60 + time.minute;

  /// Combines [selectedDate] and [time].
  /// If the result would only differ from [original] in its seconds, [original] is returned,
  /// so that unchanged times keep their precision.
  DateTime combineWithDate(TimeOfDay time, {DateTime? original}) {
    final combined = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      time.hour,
      time.minute,
    );
    if (original != null &&
        combined == DateTime(original.year, original.month, original.day, original.hour, original.minute)) {
      return original;
    }
    return combined;
  }

  void showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  /// Validates the form and the time range (the end time only if [checkEnd] is true).
  /// Shows an error and returns false if something is invalid.
  bool validateTimeRange({bool checkEnd = true}) {
    if (!formKey.currentState!.validate()) return false;
    if (checkEnd && _toMinutes(endTime) <= _toMinutes(startTime)) {
      showError(AppLocalizations.of(context)!.endTimeMustBeAfterStartTime);
      return false;
    }
    return selectedProjectId != null;
  }

  Future<bool> confirmDelete(String title, String message) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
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
    return confirmed == true;
  }

  Future<void> _addNewProject() async {
    final newProject = await ProjectDialog.show(context);
    if (newProject != null && mounted) {
      setState(() {
        selectedProjectId = newProject.id;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        selectedDate = picked;
      });
    }
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: startTime,
    );
    if (picked != null) {
      setState(() {
        startTime = picked;
        // Automatically adjust end time if it is before start time
        if (_toMinutes(endTime) <= _toMinutes(picked)) {
          endTime = adjustedEndTime(picked);
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: endTime,
    );
    if (picked != null) {
      setState(() {
        endTime = picked;
        onEndTimePicked();
      });
    }
  }

  Widget buildProjectField() {
    return ProjectDropdownFormField(
      value: selectedProjectId,
      onAddNewProject: _addNewProject,
      onChanged: (val) {
        setState(() {
          selectedProjectId = val;
        });
      },
    );
  }

  Widget buildDescriptionField({String? hintText}) {
    return TextFormField(
      controller: descriptionController,
      decoration: InputDecoration(
        labelText: AppLocalizations.of(context)!.timeblockDescription,
        hintText: hintText,
        prefixIcon: const Icon(Icons.title),
      ),
    );
  }

  Widget buildDateTile() {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.calendar_today),
      title: Text(AppLocalizations.of(context)!.date),
      subtitle: Text(_dateFormat.format(selectedDate)),
      trailing: const Icon(Icons.edit_calendar),
      onTap: _pickDate,
    );
  }

  /// Start and end time pickers. If [endText] is set, it is shown instead of [endTime].
  Widget buildTimeRow({String? endText}) {
    final l10n = AppLocalizations.of(context)!;
    final dummyStartDate = DateTime(2026, 1, 1, startTime.hour, startTime.minute);
    final dummyEndDate = DateTime(2026, 1, 1, endTime.hour, endTime.minute);
    return Row(
      children: [
        Expanded(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.access_time),
            title: Text(l10n.start),
            subtitle: Text(_timeFormat.format(dummyStartDate)),
            onTap: _pickStartTime,
          ),
        ),
        Expanded(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.access_time_filled),
            title: Text(l10n.end),
            subtitle: Text(endText ?? _timeFormat.format(dummyEndDate)),
            onTap: _pickEndTime,
          ),
        ),
      ],
    );
  }

  /// The dialog frame with delete (if [onDelete] is set), cancel and save buttons.
  Widget buildDialog({
    required String title,
    required List<Widget> children,
    required VoidCallback onSave,
    VoidCallback? onDelete,
    bool isEditing = true,
  }) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
      actions: [
        if (onDelete != null)
          TextButton.icon(
            onPressed: onDelete,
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
          onPressed: onSave,
          child: Text(isEditing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}
