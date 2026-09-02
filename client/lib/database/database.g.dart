// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $TimeblocksTable extends Timeblocks
    with TableInfo<$TimeblocksTable, Timeblock> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TimeblocksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<DateTime> date = GeneratedColumn<DateTime>(
      'date', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _startTimeMeta =
      const VerificationMeta('startTime');
  @override
  late final GeneratedColumn<DateTime> startTime = GeneratedColumn<DateTime>(
      'start_time', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _endTimeMeta =
      const VerificationMeta('endTime');
  @override
  late final GeneratedColumn<DateTime> endTime = GeneratedColumn<DateTime>(
      'end_time', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _recurrenceMeta =
      const VerificationMeta('recurrence');
  @override
  late final GeneratedColumn<String> recurrence = GeneratedColumn<String>(
      'recurrence', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<Color?, int> color =
      GeneratedColumn<int>('color', aliasedName, true,
              type: DriftSqlType.int, requiredDuringInsert: false)
          .withConverter<Color?>($TimeblocksTable.$convertercolorn);
  @override
  List<GeneratedColumn> get $columns =>
      [id, title, date, startTime, endTime, recurrence, color];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'timeblocks';
  @override
  VerificationContext validateIntegrity(Insertable<Timeblock> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    }
    if (data.containsKey('date')) {
      context.handle(
          _dateMeta, date.isAcceptableOrUnknown(data['date']!, _dateMeta));
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('start_time')) {
      context.handle(_startTimeMeta,
          startTime.isAcceptableOrUnknown(data['start_time']!, _startTimeMeta));
    } else if (isInserting) {
      context.missing(_startTimeMeta);
    }
    if (data.containsKey('end_time')) {
      context.handle(_endTimeMeta,
          endTime.isAcceptableOrUnknown(data['end_time']!, _endTimeMeta));
    } else if (isInserting) {
      context.missing(_endTimeMeta);
    }
    if (data.containsKey('recurrence')) {
      context.handle(
          _recurrenceMeta,
          recurrence.isAcceptableOrUnknown(
              data['recurrence']!, _recurrenceMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Timeblock map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Timeblock(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      date: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}date'])!,
      startTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}start_time'])!,
      endTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}end_time'])!,
      recurrence: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}recurrence']),
      color: $TimeblocksTable.$convertercolorn.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color'])),
    );
  }

  @override
  $TimeblocksTable createAlias(String alias) {
    return $TimeblocksTable(attachedDatabase, alias);
  }

  static TypeConverter<Color, int> $convertercolor = const ColorConverter();
  static TypeConverter<Color?, int?> $convertercolorn =
      NullAwareTypeConverter.wrap($convertercolor);
}

class Timeblock extends DataClass implements Insertable<Timeblock> {
  final int id;
  final String title;
  final DateTime date;
  final DateTime startTime;
  final DateTime endTime;
  final String? recurrence;
  final Color? color;
  const Timeblock(
      {required this.id,
      required this.title,
      required this.date,
      required this.startTime,
      required this.endTime,
      this.recurrence,
      this.color});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['date'] = Variable<DateTime>(date);
    map['start_time'] = Variable<DateTime>(startTime);
    map['end_time'] = Variable<DateTime>(endTime);
    if (!nullToAbsent || recurrence != null) {
      map['recurrence'] = Variable<String>(recurrence);
    }
    if (!nullToAbsent || color != null) {
      map['color'] =
          Variable<int>($TimeblocksTable.$convertercolorn.toSql(color));
    }
    return map;
  }

  TimeblocksCompanion toCompanion(bool nullToAbsent) {
    return TimeblocksCompanion(
      id: Value(id),
      title: Value(title),
      date: Value(date),
      startTime: Value(startTime),
      endTime: Value(endTime),
      recurrence: recurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(recurrence),
      color:
          color == null && nullToAbsent ? const Value.absent() : Value(color),
    );
  }

  factory Timeblock.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Timeblock(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      date: serializer.fromJson<DateTime>(json['date']),
      startTime: serializer.fromJson<DateTime>(json['startTime']),
      endTime: serializer.fromJson<DateTime>(json['endTime']),
      recurrence: serializer.fromJson<String?>(json['recurrence']),
      color: serializer.fromJson<Color?>(json['color']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'date': serializer.toJson<DateTime>(date),
      'startTime': serializer.toJson<DateTime>(startTime),
      'endTime': serializer.toJson<DateTime>(endTime),
      'recurrence': serializer.toJson<String?>(recurrence),
      'color': serializer.toJson<Color?>(color),
    };
  }

  Timeblock copyWith(
          {int? id,
          String? title,
          DateTime? date,
          DateTime? startTime,
          DateTime? endTime,
          Value<String?> recurrence = const Value.absent(),
          Value<Color?> color = const Value.absent()}) =>
      Timeblock(
        id: id ?? this.id,
        title: title ?? this.title,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        recurrence: recurrence.present ? recurrence.value : this.recurrence,
        color: color.present ? color.value : this.color,
      );
  Timeblock copyWithCompanion(TimeblocksCompanion data) {
    return Timeblock(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      date: data.date.present ? data.date.value : this.date,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      recurrence:
          data.recurrence.present ? data.recurrence.value : this.recurrence,
      color: data.color.present ? data.color.value : this.color,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Timeblock(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('color: $color')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, date, startTime, endTime, recurrence, color);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Timeblock &&
          other.id == this.id &&
          other.title == this.title &&
          other.date == this.date &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.recurrence == this.recurrence &&
          other.color == this.color);
}

class TimeblocksCompanion extends UpdateCompanion<Timeblock> {
  final Value<int> id;
  final Value<String> title;
  final Value<DateTime> date;
  final Value<DateTime> startTime;
  final Value<DateTime> endTime;
  final Value<String?> recurrence;
  final Value<Color?> color;
  const TimeblocksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.date = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.color = const Value.absent(),
  });
  TimeblocksCompanion.insert({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    required DateTime date,
    required DateTime startTime,
    required DateTime endTime,
    this.recurrence = const Value.absent(),
    this.color = const Value.absent(),
  })  : date = Value(date),
        startTime = Value(startTime),
        endTime = Value(endTime);
  static Insertable<Timeblock> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<DateTime>? date,
    Expression<DateTime>? startTime,
    Expression<DateTime>? endTime,
    Expression<String>? recurrence,
    Expression<int>? color,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (date != null) 'date': date,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (recurrence != null) 'recurrence': recurrence,
      if (color != null) 'color': color,
    });
  }

  TimeblocksCompanion copyWith(
      {Value<int>? id,
      Value<String>? title,
      Value<DateTime>? date,
      Value<DateTime>? startTime,
      Value<DateTime>? endTime,
      Value<String?>? recurrence,
      Value<Color?>? color}) {
    return TimeblocksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      recurrence: recurrence ?? this.recurrence,
      color: color ?? this.color,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (date.present) {
      map['date'] = Variable<DateTime>(date.value);
    }
    if (startTime.present) {
      map['start_time'] = Variable<DateTime>(startTime.value);
    }
    if (endTime.present) {
      map['end_time'] = Variable<DateTime>(endTime.value);
    }
    if (recurrence.present) {
      map['recurrence'] = Variable<String>(recurrence.value);
    }
    if (color.present) {
      map['color'] =
          Variable<int>($TimeblocksTable.$convertercolorn.toSql(color.value));
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimeblocksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('color: $color')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $TimeblocksTable timeblocks = $TimeblocksTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [timeblocks];
}

typedef $$TimeblocksTableCreateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<String> title,
  required DateTime date,
  required DateTime startTime,
  required DateTime endTime,
  Value<String?> recurrence,
  Value<Color?> color,
});
typedef $$TimeblocksTableUpdateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<String> title,
  Value<DateTime> date,
  Value<DateTime> startTime,
  Value<DateTime> endTime,
  Value<String?> recurrence,
  Value<Color?> color,
});

class $$TimeblocksTableFilterComposer
    extends Composer<_$AppDatabase, $TimeblocksTable> {
  $$TimeblocksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Color?, Color, int> get color =>
      $composableBuilder(
          column: $table.color,
          builder: (column) => ColumnWithTypeConverterFilters(column));
}

class $$TimeblocksTableOrderingComposer
    extends Composer<_$AppDatabase, $TimeblocksTable> {
  $$TimeblocksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get color => $composableBuilder(
      column: $table.color, builder: (column) => ColumnOrderings(column));
}

class $$TimeblocksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TimeblocksTable> {
  $$TimeblocksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<DateTime> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<DateTime> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumn<DateTime> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  GeneratedColumn<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Color?, int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);
}

class $$TimeblocksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $TimeblocksTable,
    Timeblock,
    $$TimeblocksTableFilterComposer,
    $$TimeblocksTableOrderingComposer,
    $$TimeblocksTableAnnotationComposer,
    $$TimeblocksTableCreateCompanionBuilder,
    $$TimeblocksTableUpdateCompanionBuilder,
    (Timeblock, BaseReferences<_$AppDatabase, $TimeblocksTable, Timeblock>),
    Timeblock,
    PrefetchHooks Function()> {
  $$TimeblocksTableTableManager(_$AppDatabase db, $TimeblocksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TimeblocksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TimeblocksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TimeblocksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<DateTime> startTime = const Value.absent(),
            Value<DateTime> endTime = const Value.absent(),
            Value<String?> recurrence = const Value.absent(),
            Value<Color?> color = const Value.absent(),
          }) =>
              TimeblocksCompanion(
            id: id,
            title: title,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            color: color,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            required DateTime date,
            required DateTime startTime,
            required DateTime endTime,
            Value<String?> recurrence = const Value.absent(),
            Value<Color?> color = const Value.absent(),
          }) =>
              TimeblocksCompanion.insert(
            id: id,
            title: title,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            color: color,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$TimeblocksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $TimeblocksTable,
    Timeblock,
    $$TimeblocksTableFilterComposer,
    $$TimeblocksTableOrderingComposer,
    $$TimeblocksTableAnnotationComposer,
    $$TimeblocksTableCreateCompanionBuilder,
    $$TimeblocksTableUpdateCompanionBuilder,
    (Timeblock, BaseReferences<_$AppDatabase, $TimeblocksTable, Timeblock>),
    Timeblock,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db, _db.timeblocks);
}
