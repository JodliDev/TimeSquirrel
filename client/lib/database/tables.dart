import 'dart:convert';
import 'dart:ui';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'recording/recording_break.dart';

export 'dart:ui' show Color;
export 'recording/recording_break.dart';
export 'package:material_ui/material_ui.dart' show TimeOfDay;
export 'package:time_squirrel_client/wall_time.dart';

@TableIndex(name: 'projects_sync_id_hash', columns: {#syncIdHash}, unique: true)
@DataClassName('Project')
class Projects extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get name => text()();
  IntColumn get color => integer().map(const ColorConverter())();
  // Payment type new recordings of this project start with: 'none', 'HOURLY', 'PER_TASK' (see constants.dart)
  TextColumn get defaultPaymentType => text().withDefault(const Constant(paymentTypeNone))();
  // Payment new recordings of this project start with. Its meaning depends on [defaultPaymentType]
  IntColumn get defaultPayment => integer().nullable()();
  // Recorded minutes (without breaks) after which a recording of this project needs a break of [autoBreakDuration].
  // Null if no breaks are added automatically (see RecordingDao.withAutoBreak)
  IntColumn get autoBreakAfter => integer().nullable()();
  // Minutes of breaks a recording needs once it exceeds [autoBreakAfter]
  IntColumn get autoBreakDuration => integer().nullable()();
}

@TableIndex(name: 'timeblocks_sync_id_hash', columns: {#syncIdHash}, unique: true)
@DataClassName('Timeblock')
class Timeblocks extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get description => text().nullable().withDefault(const Constant(''))();
  TextColumn get date => text().map(const DateConverter())();
  TextColumn get startTime => text().map(const TimeOfDayConverter())();
  TextColumn get endTime => text().map(const TimeOfDayConverter())();
  // Recurrence rule: 'none', 'DAILY', 'WEEKLY', 'MONTHLY' (iCalendar RRULE FREQ values, see constants.dart)
  TextColumn get recurrence => text()();
  // Days a weekly timeblock occurs on, as comma separated iCalendar BYDAY values from Monday to Sunday, e.g. 'MO,WE,FR'.
  // Null if it only occurs on the weekday of [date] (and for all other recurrences). [date] is always one of these days
  TextColumn get weekdays => text().nullable()();
  // Last day (inclusive) a recurring timeblock occurs on. Null means it recurs indefinitely
  TextColumn get endRecurrence => text().map(const DateConverter()).nullable()();
  // syncIdHash of the project. Not a foreign key, since entries can be synced before their project
  // (entries of a deleted project are deleted by the trigger projects_after_delete).
  // Synced as projectId, which is what the server expects
  @JsonKey('projectId')
  TextColumn get projectHashId => text()();
  TextColumn get overrideFor => text().nullable()();
  // Days on which a recurring timeblock does not occur, stored as a JSON array of `YYYY-MM-DD` strings
  TextColumn get exceptionDates => text().map(const DateListConverter()).withDefault(const Constant('[]'))();
  // Whether a notification reminds of the timeblock when it starts (not for team timeblocks, see timeblock_reminders.dart)
  BoolColumn get hasReminder => boolean().withDefault(const Constant(false))();
}

@TableIndex(name: 'recordings_sync_id_hash', columns: {#syncIdHash}, unique: true)
@DataClassName('Recording')
class Recordings extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  // syncIdHash of the project. Not a foreign key, since entries can be synced before their project
  // (entries of a deleted project are deleted by the trigger projects_after_delete).
  // Synced as projectId, which is what the server expects
  @JsonKey('projectId')
  TextColumn get projectHashId => text()();
  TextColumn get description => text().nullable()();
  TextColumn get date => text().map(const DateConverter())();
  TextColumn get startTime => text().map(const WallTimeConverter())();
  // Null while the recording is running
  TextColumn get endTime => text().map(const WallTimeConverter()).nullable()();
  // 'none', 'HOURLY', 'PER_TASK' (see constants.dart)
  TextColumn get paymentType => text().withDefault(const Constant(paymentTypeNone))();
  // Hourly rate or payment per task, depending on [paymentType]
  IntColumn get payment => integer().nullable()();
  // Breaks on the day of the recording, which are not counted as recorded time. Sorted, without overlaps and within
  // the recording (see RecordingBreak.normalize). Stored as a JSON array
  TextColumn get breaks => text().map(const BreakListConverter()).withDefault(const Constant('[]'))();
}

@TableIndex(name: 'tasks_sync_id_hash', columns: {#syncIdHash}, unique: true)
@DataClassName('Task')
class Tasks extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  // When the task was marked as done. Null while it is not done (or if it was marked as done before this was stored).
  // Synced to CalDav as COMPLETED
  DateTimeColumn get completeDate => dateTime().nullable()();
  // syncIdHash of the project. Not a foreign key, since entries can be synced before their project
  // (entries of a deleted project are deleted by the trigger projects_after_delete).
  // Synced as projectId, which is what the server expects
  @JsonKey('projectId')
  TextColumn get projectHashId => text()();
  // First day (inclusive) the task is shown on (except in the task list of the project, which shows all tasks).
  // Null means the task is always shown. Synced to CalDav as DTSTART
  TextColumn get beginDate => text().map(const DateConverter()).nullable()();
  // Last day (inclusive) the task should be done on. Not before [beginDate]. Synced to CalDav as DUE
  TextColumn get dueDate => text().map(const DateConverter()).nullable()();
  // When a notification reminds of the task (only for open tasks that are not team tasks, see task_reminders.dart).
  // Synced to CalDav as a VALARM
  DateTimeColumn get reminderDate => dateTime().nullable()();
  // Priority as in CalDav: 0 is undefined, 1 the highest and 9 the lowest (see TaskPriority for the levels the app shows).
  // Synced to CalDav as PRIORITY
  IntColumn get priority => integer().withDefault(const Constant(0))();
  // Position of the task in its project: tasks are sorted ascending, ties by id (see TaskDao.watchTasksForProject).
  // New tasks get the seconds since 2001-01-01 (like Apple Reminders), so they are sorted after older ones.
  // Synced to CalDav as X-APPLE-SORT-ORDER
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  // Tags the task list groups the tasks by (a task with several tags is shown in each of their groups).
  // Stored as a JSON array of strings. Synced to CalDav as CATEGORIES
  TextColumn get tags => text().map(const StringListConverter()).withDefault(const Constant('[]'))();
  // userId of the team member the task is assigned to. Only used for team tasks (removed when a task leaves the team).
  // Not synced to CalDav
  IntColumn get assignedTo => integer().nullable()();
}

@DataClassName('Setting')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('Deletion')
class Deletions extends Table with AutoIncrementingPrimaryKey {
  TextColumn get table => text()();
  TextColumn get syncIdHash => text()();
  DateTimeColumn get deleteDate => dateTime()();
}

mixin AutoIncrementingPrimaryKey on Table {
  IntColumn get id => integer().autoIncrement()();
}

mixin SyncableTable on AutoIncrementingPrimaryKey {
  DateTimeColumn get lastChange => dateTime().withDefault(currentDateAndTime)();
  // Identifies the entry on all devices. Unique (see the index of each table)
  TextColumn get syncIdHash => text().withDefault(const Constant(''))();
  // Sync user that created the entry (set by the server). Null for entries that were not synced yet, which belong to this user
  IntColumn get userId => integer().nullable()();
  // Whether the entry is shared with all members of the team. Entries of team projects are always team entries
  BoolColumn get isTeam => boolean().withDefault(const Constant(false))();
  // Whether the entry was changed on this device and the server did not accept the change yet
  BoolColumn get needsUpload => boolean().withDefault(const Constant(true))();
}

class ColorConverter extends TypeConverter<Color, int> with JsonTypeConverter <Color, int> {
  const ColorConverter();

  @override
  Color fromSql(int fromDb) => Color(fromDb);

  @override
  int toSql(Color value) => value.toARGB32();
}


/// Stores a day as `YYYY-MM-DD` (in the database and in JSON).
/// The day is independent of time zones, it is read back as local midnight.
class DateConverter extends TypeConverter<DateTime, String> with JsonTypeConverter<DateTime, String> {
  const DateConverter();

  @override
  DateTime fromSql(String fromDb) {
    final date = DateTime.parse(fromDb);
    return DateTime(date.year, date.month, date.day);
  }

  @override
  String toSql(DateTime value) => formatDate(value);
}

/// Stores a list of days as a JSON array of `YYYY-MM-DD` strings (in the database) and as a list of these strings in JSON.
class DateListConverter extends TypeConverter<List<DateTime>, String> with JsonTypeConverter2<List<DateTime>, String, List<dynamic>> {
  const DateListConverter();

  static const _dateConverter = DateConverter();

  @override
  List<DateTime> fromSql(String fromDb) => fromJson(jsonDecode(fromDb) as List<dynamic>);

  @override
  String toSql(List<DateTime> value) => jsonEncode(toJson(value));

  @override
  List<DateTime> fromJson(List<dynamic> json) => json.map((date) => _dateConverter.fromSql(date as String)).toList();

  @override
  List<String> toJson(List<DateTime> value) => value.map(_dateConverter.toSql).toList();
}

/// Stores a list of strings as a JSON array (in the database) and as a list in JSON.
class StringListConverter extends TypeConverter<List<String>, String> with JsonTypeConverter2<List<String>, String, List<dynamic>> {
  const StringListConverter();

  @override
  List<String> fromSql(String fromDb) => fromJson(jsonDecode(fromDb) as List<dynamic>);

  @override
  String toSql(List<String> value) => jsonEncode(value);

  @override
  List<String> fromJson(List<dynamic> json) => json.cast<String>();

  @override
  List<dynamic> toJson(List<String> value) => value;
}

/// Stores a wall clock time as `HH:mm` (in the database and in JSON).
class TimeOfDayConverter extends TypeConverter<TimeOfDay, String> with JsonTypeConverter<TimeOfDay, String> {
  const TimeOfDayConverter();

  @override
  TimeOfDay fromSql(String fromDb) {
    final [hour, minute] = fromDb.split(':');
    return TimeOfDay(hour: int.parse(hour), minute: int.parse(minute));
  }

  @override
  String toSql(TimeOfDay value) => format24hTime(value);
}


/// Stores a wall clock time as `HH:mm:ss` (in the database and in JSON).
/// Older entries stored as `HH:mm` are still read. As strings, they sort before the same time with seconds.
class WallTimeConverter extends TypeConverter<WallTime, String> with JsonTypeConverter<WallTime, String> {
  const WallTimeConverter();

  @override
  WallTime fromSql(String fromDb) {
    final parts = fromDb.split(':');
    return WallTime(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
      second: parts.length > 2 ? int.parse(parts[2]) : 0,
    );
  }

  @override
  String toSql(WallTime value) => format24hTimeWithSeconds(value);
}
