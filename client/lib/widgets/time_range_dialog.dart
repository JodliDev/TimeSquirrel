import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/database/database.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../wall_time.dart';
import 'description_form_field.dart';
import 'project_autocomplete_form_field.dart';

/// Shared state and form fields of dialogs that edit an entry of a project
/// that takes place on a single day between a start and an end time.
mixin TimeRangeDialogMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  final formKey = GlobalKey<FormState>();
  late DateTime selectedDate;
  /// Times picked in the dialog have no seconds. Seconds are only kept from times passed in (e.g. of a recording).
  late WallTime startTime;
  late WallTime endTime;
  String? selectedProjectHashId;
  String? description;
  /// Shown inside the dialog, above its buttons
  String? errorText;
  void onProjectChange(Project _) {}

  static final _dateFormat = DateFormat.yMMMEd();
  static final _timeFormat = DateFormat.Hm();

  /// The end time used when the start time was changed to a value at or after [endTime].
  /// One hour after [start], but never past midnight.
  WallTime adjustedEndTime(WallTime start) {
    final startDateTime = start.onDate(DateTime(2026));
    final range = clampToSingleDay(startDateTime, startDateTime.add(const Duration(hours: 1)));
    // Dropping the seconds of 23:59:59 keeps the end time consistent with picked times
    return WallTime(hour: range.end.hour, minute: range.end.minute);
  }

  /// Called (inside [setState]) after the user picked a new [endTime].
  void onEndTimePicked() {}

  /// Combines [selectedDate] and [time].
  DateTime combineWithDate(WallTime time) => time.onDate(selectedDate);

  /// Shows [message] inside the dialog until [clearError] is called
  void showError(String message) {
    if (mounted) setState(() => errorText = message);
  }

  void clearError() {
    if (errorText != null && mounted) setState(() => errorText = null);
  }

  /// Validates the form and the time range (the end time only if [checkEnd] is true).
  /// Shows an error and returns false if something is invalid.
  bool validateTimeRange({bool checkEnd = true}) {
    clearError();
    if (!formKey.currentState!.validate()) return false;
    if (checkEnd && !endTime.isAfter(startTime)) {
      showError(AppLocalizations.of(context)!.endTimeMustBeAfterStartTime);
      return false;
    }
    return selectedProjectHashId != null;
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
        errorText = null;
      });
    }
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: startTime.toTimeOfDay(),
    );
    if (picked != null) {
      setState(() {
        startTime = WallTime.fromTimeOfDay(picked);
        errorText = null;
        // Automatically adjust end time if it is before start time
        if (!endTime.isAfter(startTime)) {
          endTime = adjustedEndTime(startTime);
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: endTime.toTimeOfDay(),
    );
    if (picked != null) {
      setState(() {
        endTime = WallTime.fromTimeOfDay(picked);
        errorText = null;
        onEndTimePicked();
      });
    }
  }

  /// [createTable] is the table of the edited entry, so only team projects it can be added to are offered
  Widget buildProjectField({String? createTable}) {
    return ProjectAutocompleteFormField(
      value: selectedProjectHashId,
      createTable: createTable,
      onChanged: (val) {
        setState(() {
          selectedProjectHashId = val.syncIdHash;
          onProjectChange(val);
        });
      },
    );
  }

  Widget buildDescriptionField({String? hintText}) {
    return DescriptionFormField(
      hintText: hintText,
      initialValue: description,
      onChanged: (value) => description = value,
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
    final dummyStartDate = startTime.onDate(DateTime(2026));
    final dummyEndDate = endTime.onDate(DateTime(2026));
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
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ),
          ),
          // Outside of the scroll view so it is visible without scrolling
          if (errorText != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(errorText!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      ),
      actions: [
        if (onDelete != null)
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete, color: Colors.red),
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
