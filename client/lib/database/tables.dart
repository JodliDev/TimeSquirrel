import 'dart:ui';

export 'dart:ui' show Color;

import 'package:drift/drift.dart';

@DataClassName('Project')
class Projects extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get name => text()();
  IntColumn get color => integer().map(const ColorConverter())();
}

@DataClassName('Timeblock')
class Timeblocks extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  TextColumn get description => text().nullable().withDefault(const Constant(''))();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime()();
  // Recurrence rule: 'none', 'daily', 'weekly' (see constants.dart)
  TextColumn get recurrence => text()();
  // Last day (inclusive) a recurring timeblock occurs on. Null means it recurs indefinitely
  DateTimeColumn get endRecurrence => dateTime().nullable()();
  IntColumn get projectId => integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get overrideFor => text().nullable()();
  BoolColumn get overrideDeletion => boolean().nullable().withDefault(const Constant(false))();
}

@DataClassName('Recording')
class Recordings extends Table with AutoIncrementingPrimaryKey, SyncableTable {
  IntColumn get projectId => integer().references(Projects, #id, onDelete: KeyAction.cascade)();
  TextColumn get description => text().nullable()();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime().nullable()();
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
