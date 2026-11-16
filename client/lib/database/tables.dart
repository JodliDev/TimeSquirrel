import 'dart:convert';
import 'dart:ui';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:time_squirrel_client/methods.dart';

export 'dart:ui' show Color;
export 'package:material_ui/material_ui.dart' show TimeOfDay;

@DataClassName('Project')
class Projects extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get name => text()();
  IntColumn get color => integer().map(const ColorConverter())();
}

@DataClassName('Timeblock')
class Timeblocks extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get description => text().nullable().withDefault(const Constant(''))();
  TextColumn get date => text().map(const DateConverter())();
  TextColumn get startTime => text().map(const TimeOfDayConverter())();
  TextColumn get endTime => text().map(const TimeOfDayConverter())();
  // Recurrence rule: 'none', 'daily', 'weekly' (see constants.dart)
  TextColumn get recurrence => text()();
  // Last day (inclusive) a recurring timeblock occurs on. Null means it recurs indefinitely
  TextColumn get endRecurrence => text().map(const DateConverter()).nullable()();
  IntColumn get projectId => integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get overrideFor => text().nullable()();
  // Days on which a recurring timeblock does not occur, stored as a JSON array of `YYYY-MM-DD` strings
  TextColumn get exceptionDates => text().map(const DateListConverter()).withDefault(const Constant('[]'))();
  // Whether a floating notification is shown while the timeblock is active
  BoolColumn get hasFloatingNotification => boolean().withDefault(const Constant(false))();
}

@DataClassName('Recording')
class Recordings extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  IntColumn get projectId => integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get description => text().nullable()();
  TextColumn get date => text().map(const DateConverter())();
  TextColumn get startTime => text().map(const TimeOfDayConverter())();
  // Null while the recording is running
  TextColumn get endTime => text().map(const TimeOfDayConverter()).nullable()();
}

@DataClassName('Task')
class Tasks extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get title => text()();
  TextColumn get description => text().withDefault(const Constant(''))();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  IntColumn get projectId => integer().references(Projects, #id, onDelete: KeyAction.cascade)();
}

@DataClassName('SyncState')
class SyncStates extends Table {
  DateTimeColumn get lastSync => dateTime().nullable()();
  TextColumn get url => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(false))();
  IntColumn get userId => integer().nullable()();
  TextColumn get token => text().nullable()();

  @override
  Set<Column> get primaryKey => {url};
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
  TextColumn get syncIdHash => text().withDefault(const Constant(''))();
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

/// Stores a wall clock time as `HH:mm` (in the database and in JSON).
class TimeOfDayConverter extends TypeConverter<TimeOfDay, String> with JsonTypeConverter<TimeOfDay, String> {
  const TimeOfDayConverter();

  @override
  TimeOfDay fromSql(String fromDb) {
    final [hour, minute] = fromDb.split(':');
    return TimeOfDay(hour: int.parse(hour), minute: int.parse(minute));
  }

  @override
  String toSql(TimeOfDay value) => formatTime(value);
}

