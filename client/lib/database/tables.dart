import 'dart:ui';

export 'dart:ui' show Color;

import 'package:drift/drift.dart';

@DataClassName('Timeblock')
class Timeblocks extends Table with AutoIncrementingPrimaryKey {
  TextColumn get title => text().withDefault(const Constant(''))();
  DateTimeColumn get date => dateTime()();
  DateTimeColumn get startTime => dateTime()();
  DateTimeColumn get endTime => dateTime()();
  // Recurrence rule: null / 'none', 'daily', 'weekly'
  TextColumn get recurrence => text().nullable()();
  IntColumn get color => integer().map(const ColorConverter()).nullable()();
}

// Tables can mix-in common definitions if needed
mixin AutoIncrementingPrimaryKey on Table {
  IntColumn get id => integer().autoIncrement()();
}

class ColorConverter extends TypeConverter<Color, int> {
  const ColorConverter();

  @override
  Color fromSql(int fromDb) => Color(fromDb);

  @override
  // ignore: deprecated_member_use
  int toSql(Color value) => value.value;
}
