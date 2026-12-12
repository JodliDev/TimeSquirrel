import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';

import '../database.dart';

/// Priority levels of a Task entry, as CalDav clients show them.
/// [Task.priority] stores the number of CalDav (0 is undefined, 1 the highest and 9 the lowest),
/// so values set by CalDav clients are kept. They are grouped into levels as defined by RFC 5545
/// (1-4 high, 5 medium, 6-9 low). Selecting a level stores its [value].
enum TaskPriority {
  none(0),
  low(9),
  medium(5),
  high(1);

  /// Number stored in [Task.priority] when this level is selected
  final int value;

  const TaskPriority(this.value);

  /// Level of the CalDav priority [priority]. Values outside of 1-9 have no priority
  static TaskPriority of(int priority) => switch (priority) {
    >= 1 && <= 4 => high,
    5 => medium,
    >= 6 && <= 9 => low,
    _ => none,
  };

  MaterialColor? getColor() => switch (this) {
    TaskPriority.none => null,
    TaskPriority.low => Colors.blue,
    TaskPriority.medium => Colors.orange,
    TaskPriority.high => Colors.red,
  };


  String label(AppLocalizations l10n) => switch (this) {
    TaskPriority.none => l10n.taskPriorityNone,
    TaskPriority.low => l10n.taskPriorityLow,
    TaskPriority.medium => l10n.taskPriorityMedium,
    TaskPriority.high => l10n.taskPriorityHigh,
  };
}

extension TaskPriorityLevel on Task {
  TaskPriority get priorityLevel => TaskPriority.of(priority);
}
