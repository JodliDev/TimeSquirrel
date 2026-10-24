// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ProjectsTable extends Projects with TableInfo<$ProjectsTable, Project> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProjectsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  late final GeneratedColumnWithTypeConverter<Color, int> color =
      GeneratedColumn<int>('color', aliasedName, false,
              type: DriftSqlType.int, requiredDuringInsert: true)
          .withConverter<Color>($ProjectsTable.$convertercolor);
  @override
  List<GeneratedColumn> get $columns =>
      [id, lastChange, syncIdHash, name, color];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'projects';
  @override
  VerificationContext validateIntegrity(Insertable<Project> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Project map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Project(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      color: $ProjectsTable.$convertercolor.fromSql(attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color'])!),
    );
  }

  @override
  $ProjectsTable createAlias(String alias) {
    return $ProjectsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<Color, int, int> $convertercolor =
      const ColorConverter();
}

class Project extends DataClass implements Insertable<Project> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final String name;
  final Color color;
  const Project(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.name,
      required this.color});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['name'] = Variable<String>(name);
    {
      map['color'] = Variable<int>($ProjectsTable.$convertercolor.toSql(color));
    }
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      name: Value(name),
      color: Value(color),
    );
  }

  factory Project.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Project(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      name: serializer.fromJson<String>(json['name']),
      color: $ProjectsTable.$convertercolor
          .fromJson(serializer.fromJson<int>(json['color'])),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'name': serializer.toJson<String>(name),
      'color':
          serializer.toJson<int>($ProjectsTable.$convertercolor.toJson(color)),
    };
  }

  Project copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          String? name,
          Color? color}) =>
      Project(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        name: name ?? this.name,
        color: color ?? this.color,
      );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('name: $name, ')
          ..write('color: $color')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, lastChange, syncIdHash, name, color);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.name == this.name &&
          other.color == this.color);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<String> name;
  final Value<Color> color;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
  });
  ProjectsCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    required String name,
    required Color color,
  })  : name = Value(name),
        color = Value(color);
  static Insertable<Project> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<String>? name,
    Expression<int>? color,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
    });
  }

  ProjectsCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<String>? name,
      Value<Color>? color}) {
    return ProjectsCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      name: name ?? this.name,
      color: color ?? this.color,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] =
          Variable<int>($ProjectsTable.$convertercolor.toSql(color.value));
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProjectsCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('name: $name, ')
          ..write('color: $color')
          ..write(')'))
        .toString();
  }
}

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
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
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
      'recurrence', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _endRecurrenceMeta =
      const VerificationMeta('endRecurrence');
  @override
  late final GeneratedColumn<DateTime> endRecurrence =
      GeneratedColumn<DateTime>('end_recurrence', aliasedName, true,
          type: DriftSqlType.dateTime, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<Color, int> color =
      GeneratedColumn<int>('color', aliasedName, false,
              type: DriftSqlType.int, requiredDuringInsert: true)
          .withConverter<Color>($TimeblocksTable.$convertercolor);
  static const VerificationMeta _projectIdMeta =
      const VerificationMeta('projectId');
  @override
  late final GeneratedColumn<int> projectId = GeneratedColumn<int>(
      'project_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES projects (id)'));
  static const VerificationMeta _overrideForMeta =
      const VerificationMeta('overrideFor');
  @override
  late final GeneratedColumn<String> overrideFor = GeneratedColumn<String>(
      'override_for', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _overrideDeletionMeta =
      const VerificationMeta('overrideDeletion');
  @override
  late final GeneratedColumn<bool> overrideDeletion = GeneratedColumn<bool>(
      'override_deletion', aliasedName, true,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("override_deletion" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        lastChange,
        syncIdHash,
        title,
        date,
        startTime,
        endTime,
        recurrence,
        endRecurrence,
        color,
        projectId,
        overrideFor,
        overrideDeletion
      ];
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
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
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
    } else if (isInserting) {
      context.missing(_recurrenceMeta);
    }
    if (data.containsKey('end_recurrence')) {
      context.handle(
          _endRecurrenceMeta,
          endRecurrence.isAcceptableOrUnknown(
              data['end_recurrence']!, _endRecurrenceMeta));
    }
    if (data.containsKey('project_id')) {
      context.handle(_projectIdMeta,
          projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta));
    } else if (isInserting) {
      context.missing(_projectIdMeta);
    }
    if (data.containsKey('override_for')) {
      context.handle(
          _overrideForMeta,
          overrideFor.isAcceptableOrUnknown(
              data['override_for']!, _overrideForMeta));
    }
    if (data.containsKey('override_deletion')) {
      context.handle(
          _overrideDeletionMeta,
          overrideDeletion.isAcceptableOrUnknown(
              data['override_deletion']!, _overrideDeletionMeta));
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
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      date: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}date'])!,
      startTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}start_time'])!,
      endTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}end_time'])!,
      recurrence: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}recurrence'])!,
      endRecurrence: attachedDatabase.typeMapping.read(
          DriftSqlType.dateTime, data['${effectivePrefix}end_recurrence']),
      color: $TimeblocksTable.$convertercolor.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color'])!),
      projectId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}project_id'])!,
      overrideFor: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}override_for']),
      overrideDeletion: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}override_deletion']),
    );
  }

  @override
  $TimeblocksTable createAlias(String alias) {
    return $TimeblocksTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<Color, int, int> $convertercolor =
      const ColorConverter();
}

class Timeblock extends DataClass implements Insertable<Timeblock> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final String title;
  final DateTime date;
  final DateTime startTime;
  final DateTime endTime;
  final String recurrence;
  final DateTime? endRecurrence;
  final Color color;
  final int projectId;
  final String? overrideFor;
  final bool? overrideDeletion;
  const Timeblock(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.title,
      required this.date,
      required this.startTime,
      required this.endTime,
      required this.recurrence,
      this.endRecurrence,
      required this.color,
      required this.projectId,
      this.overrideFor,
      this.overrideDeletion});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['title'] = Variable<String>(title);
    map['date'] = Variable<DateTime>(date);
    map['start_time'] = Variable<DateTime>(startTime);
    map['end_time'] = Variable<DateTime>(endTime);
    map['recurrence'] = Variable<String>(recurrence);
    if (!nullToAbsent || endRecurrence != null) {
      map['end_recurrence'] = Variable<DateTime>(endRecurrence);
    }
    {
      map['color'] =
          Variable<int>($TimeblocksTable.$convertercolor.toSql(color));
    }
    map['project_id'] = Variable<int>(projectId);
    if (!nullToAbsent || overrideFor != null) {
      map['override_for'] = Variable<String>(overrideFor);
    }
    if (!nullToAbsent || overrideDeletion != null) {
      map['override_deletion'] = Variable<bool>(overrideDeletion);
    }
    return map;
  }

  TimeblocksCompanion toCompanion(bool nullToAbsent) {
    return TimeblocksCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      title: Value(title),
      date: Value(date),
      startTime: Value(startTime),
      endTime: Value(endTime),
      recurrence: Value(recurrence),
      endRecurrence: endRecurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(endRecurrence),
      color: Value(color),
      projectId: Value(projectId),
      overrideFor: overrideFor == null && nullToAbsent
          ? const Value.absent()
          : Value(overrideFor),
      overrideDeletion: overrideDeletion == null && nullToAbsent
          ? const Value.absent()
          : Value(overrideDeletion),
    );
  }

  factory Timeblock.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Timeblock(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      title: serializer.fromJson<String>(json['title']),
      date: serializer.fromJson<DateTime>(json['date']),
      startTime: serializer.fromJson<DateTime>(json['startTime']),
      endTime: serializer.fromJson<DateTime>(json['endTime']),
      recurrence: serializer.fromJson<String>(json['recurrence']),
      endRecurrence: serializer.fromJson<DateTime?>(json['endRecurrence']),
      color: $TimeblocksTable.$convertercolor
          .fromJson(serializer.fromJson<int>(json['color'])),
      projectId: serializer.fromJson<int>(json['projectId']),
      overrideFor: serializer.fromJson<String?>(json['overrideFor']),
      overrideDeletion: serializer.fromJson<bool?>(json['overrideDeletion']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'title': serializer.toJson<String>(title),
      'date': serializer.toJson<DateTime>(date),
      'startTime': serializer.toJson<DateTime>(startTime),
      'endTime': serializer.toJson<DateTime>(endTime),
      'recurrence': serializer.toJson<String>(recurrence),
      'endRecurrence': serializer.toJson<DateTime?>(endRecurrence),
      'color': serializer
          .toJson<int>($TimeblocksTable.$convertercolor.toJson(color)),
      'projectId': serializer.toJson<int>(projectId),
      'overrideFor': serializer.toJson<String?>(overrideFor),
      'overrideDeletion': serializer.toJson<bool?>(overrideDeletion),
    };
  }

  Timeblock copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          String? title,
          DateTime? date,
          DateTime? startTime,
          DateTime? endTime,
          String? recurrence,
          Value<DateTime?> endRecurrence = const Value.absent(),
          Color? color,
          int? projectId,
          Value<String?> overrideFor = const Value.absent(),
          Value<bool?> overrideDeletion = const Value.absent()}) =>
      Timeblock(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        title: title ?? this.title,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        recurrence: recurrence ?? this.recurrence,
        endRecurrence:
            endRecurrence.present ? endRecurrence.value : this.endRecurrence,
        color: color ?? this.color,
        projectId: projectId ?? this.projectId,
        overrideFor: overrideFor.present ? overrideFor.value : this.overrideFor,
        overrideDeletion: overrideDeletion.present
            ? overrideDeletion.value
            : this.overrideDeletion,
      );
  Timeblock copyWithCompanion(TimeblocksCompanion data) {
    return Timeblock(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      title: data.title.present ? data.title.value : this.title,
      date: data.date.present ? data.date.value : this.date,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      recurrence:
          data.recurrence.present ? data.recurrence.value : this.recurrence,
      endRecurrence: data.endRecurrence.present
          ? data.endRecurrence.value
          : this.endRecurrence,
      color: data.color.present ? data.color.value : this.color,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      overrideFor:
          data.overrideFor.present ? data.overrideFor.value : this.overrideFor,
      overrideDeletion: data.overrideDeletion.present
          ? data.overrideDeletion.value
          : this.overrideDeletion,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Timeblock(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('title: $title, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('endRecurrence: $endRecurrence, ')
          ..write('color: $color, ')
          ..write('projectId: $projectId, ')
          ..write('overrideFor: $overrideFor, ')
          ..write('overrideDeletion: $overrideDeletion')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      lastChange,
      syncIdHash,
      title,
      date,
      startTime,
      endTime,
      recurrence,
      endRecurrence,
      color,
      projectId,
      overrideFor,
      overrideDeletion);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Timeblock &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.title == this.title &&
          other.date == this.date &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.recurrence == this.recurrence &&
          other.endRecurrence == this.endRecurrence &&
          other.color == this.color &&
          other.projectId == this.projectId &&
          other.overrideFor == this.overrideFor &&
          other.overrideDeletion == this.overrideDeletion);
}

class TimeblocksCompanion extends UpdateCompanion<Timeblock> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<String> title;
  final Value<DateTime> date;
  final Value<DateTime> startTime;
  final Value<DateTime> endTime;
  final Value<String> recurrence;
  final Value<DateTime?> endRecurrence;
  final Value<Color> color;
  final Value<int> projectId;
  final Value<String?> overrideFor;
  final Value<bool?> overrideDeletion;
  const TimeblocksCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.title = const Value.absent(),
    this.date = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.endRecurrence = const Value.absent(),
    this.color = const Value.absent(),
    this.projectId = const Value.absent(),
    this.overrideFor = const Value.absent(),
    this.overrideDeletion = const Value.absent(),
  });
  TimeblocksCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.title = const Value.absent(),
    required DateTime date,
    required DateTime startTime,
    required DateTime endTime,
    required String recurrence,
    this.endRecurrence = const Value.absent(),
    required Color color,
    required int projectId,
    this.overrideFor = const Value.absent(),
    this.overrideDeletion = const Value.absent(),
  })  : date = Value(date),
        startTime = Value(startTime),
        endTime = Value(endTime),
        recurrence = Value(recurrence),
        color = Value(color),
        projectId = Value(projectId);
  static Insertable<Timeblock> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<String>? title,
    Expression<DateTime>? date,
    Expression<DateTime>? startTime,
    Expression<DateTime>? endTime,
    Expression<String>? recurrence,
    Expression<DateTime>? endRecurrence,
    Expression<int>? color,
    Expression<int>? projectId,
    Expression<String>? overrideFor,
    Expression<bool>? overrideDeletion,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (title != null) 'title': title,
      if (date != null) 'date': date,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (recurrence != null) 'recurrence': recurrence,
      if (endRecurrence != null) 'end_recurrence': endRecurrence,
      if (color != null) 'color': color,
      if (projectId != null) 'project_id': projectId,
      if (overrideFor != null) 'override_for': overrideFor,
      if (overrideDeletion != null) 'override_deletion': overrideDeletion,
    });
  }

  TimeblocksCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<String>? title,
      Value<DateTime>? date,
      Value<DateTime>? startTime,
      Value<DateTime>? endTime,
      Value<String>? recurrence,
      Value<DateTime?>? endRecurrence,
      Value<Color>? color,
      Value<int>? projectId,
      Value<String?>? overrideFor,
      Value<bool?>? overrideDeletion}) {
    return TimeblocksCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      title: title ?? this.title,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      recurrence: recurrence ?? this.recurrence,
      endRecurrence: endRecurrence ?? this.endRecurrence,
      color: color ?? this.color,
      projectId: projectId ?? this.projectId,
      overrideFor: overrideFor ?? this.overrideFor,
      overrideDeletion: overrideDeletion ?? this.overrideDeletion,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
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
    if (endRecurrence.present) {
      map['end_recurrence'] = Variable<DateTime>(endRecurrence.value);
    }
    if (color.present) {
      map['color'] =
          Variable<int>($TimeblocksTable.$convertercolor.toSql(color.value));
    }
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
    }
    if (overrideFor.present) {
      map['override_for'] = Variable<String>(overrideFor.value);
    }
    if (overrideDeletion.present) {
      map['override_deletion'] = Variable<bool>(overrideDeletion.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimeblocksCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('title: $title, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('endRecurrence: $endRecurrence, ')
          ..write('color: $color, ')
          ..write('projectId: $projectId, ')
          ..write('overrideFor: $overrideFor, ')
          ..write('overrideDeletion: $overrideDeletion')
          ..write(')'))
        .toString();
  }
}

class $RecordingsTable extends Recordings
    with TableInfo<$RecordingsTable, Recording> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RecordingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _projectIdMeta =
      const VerificationMeta('projectId');
  @override
  late final GeneratedColumn<int> projectId = GeneratedColumn<int>(
      'project_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('REFERENCES projects (id)'));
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
      'end_time', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns =>
      [id, lastChange, syncIdHash, projectId, date, startTime, endTime];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'recordings';
  @override
  VerificationContext validateIntegrity(Insertable<Recording> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    }
    if (data.containsKey('project_id')) {
      context.handle(_projectIdMeta,
          projectId.isAcceptableOrUnknown(data['project_id']!, _projectIdMeta));
    } else if (isInserting) {
      context.missing(_projectIdMeta);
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
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Recording map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Recording(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      projectId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}project_id'])!,
      date: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}date'])!,
      startTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}start_time'])!,
      endTime: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}end_time']),
    );
  }

  @override
  $RecordingsTable createAlias(String alias) {
    return $RecordingsTable(attachedDatabase, alias);
  }
}

class Recording extends DataClass implements Insertable<Recording> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int projectId;
  final DateTime date;
  final DateTime startTime;
  final DateTime? endTime;
  const Recording(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.projectId,
      required this.date,
      required this.startTime,
      this.endTime});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['project_id'] = Variable<int>(projectId);
    map['date'] = Variable<DateTime>(date);
    map['start_time'] = Variable<DateTime>(startTime);
    if (!nullToAbsent || endTime != null) {
      map['end_time'] = Variable<DateTime>(endTime);
    }
    return map;
  }

  RecordingsCompanion toCompanion(bool nullToAbsent) {
    return RecordingsCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      projectId: Value(projectId),
      date: Value(date),
      startTime: Value(startTime),
      endTime: endTime == null && nullToAbsent
          ? const Value.absent()
          : Value(endTime),
    );
  }

  factory Recording.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Recording(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      projectId: serializer.fromJson<int>(json['projectId']),
      date: serializer.fromJson<DateTime>(json['date']),
      startTime: serializer.fromJson<DateTime>(json['startTime']),
      endTime: serializer.fromJson<DateTime?>(json['endTime']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'projectId': serializer.toJson<int>(projectId),
      'date': serializer.toJson<DateTime>(date),
      'startTime': serializer.toJson<DateTime>(startTime),
      'endTime': serializer.toJson<DateTime?>(endTime),
    };
  }

  Recording copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          int? projectId,
          DateTime? date,
          DateTime? startTime,
          Value<DateTime?> endTime = const Value.absent()}) =>
      Recording(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        projectId: projectId ?? this.projectId,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime.present ? endTime.value : this.endTime,
      );
  Recording copyWithCompanion(RecordingsCompanion data) {
    return Recording(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      projectId: data.projectId.present ? data.projectId.value : this.projectId,
      date: data.date.present ? data.date.value : this.date,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Recording(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('projectId: $projectId, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, lastChange, syncIdHash, projectId, date, startTime, endTime);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Recording &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.projectId == this.projectId &&
          other.date == this.date &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime);
}

class RecordingsCompanion extends UpdateCompanion<Recording> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int> projectId;
  final Value<DateTime> date;
  final Value<DateTime> startTime;
  final Value<DateTime?> endTime;
  const RecordingsCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.projectId = const Value.absent(),
    this.date = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
  });
  RecordingsCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    required int projectId,
    required DateTime date,
    required DateTime startTime,
    this.endTime = const Value.absent(),
  })  : projectId = Value(projectId),
        date = Value(date),
        startTime = Value(startTime);
  static Insertable<Recording> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? projectId,
    Expression<DateTime>? date,
    Expression<DateTime>? startTime,
    Expression<DateTime>? endTime,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (projectId != null) 'project_id': projectId,
      if (date != null) 'date': date,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
    });
  }

  RecordingsCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int>? projectId,
      Value<DateTime>? date,
      Value<DateTime>? startTime,
      Value<DateTime?>? endTime}) {
    return RecordingsCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      projectId: projectId ?? this.projectId,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (projectId.present) {
      map['project_id'] = Variable<int>(projectId.value);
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
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecordingsCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('projectId: $projectId, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime')
          ..write(')'))
        .toString();
  }
}

class $SyncStatesTable extends SyncStates
    with TableInfo<$SyncStatesTable, SyncState> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lastSyncMeta =
      const VerificationMeta('lastSync');
  @override
  late final GeneratedColumn<DateTime> lastSync = GeneratedColumn<DateTime>(
      'last_sync', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _urlMeta = const VerificationMeta('url');
  @override
  late final GeneratedColumn<String> url = GeneratedColumn<String>(
      'url', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _enabledMeta =
      const VerificationMeta('enabled');
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
      'enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("enabled" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
      'user_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _tokenMeta = const VerificationMeta('token');
  @override
  late final GeneratedColumn<String> token = GeneratedColumn<String>(
      'token', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [lastSync, url, enabled, userId, token];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_states';
  @override
  VerificationContext validateIntegrity(Insertable<SyncState> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('last_sync')) {
      context.handle(_lastSyncMeta,
          lastSync.isAcceptableOrUnknown(data['last_sync']!, _lastSyncMeta));
    }
    if (data.containsKey('url')) {
      context.handle(
          _urlMeta, url.isAcceptableOrUnknown(data['url']!, _urlMeta));
    } else if (isInserting) {
      context.missing(_urlMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(_enabledMeta,
          enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta));
    }
    if (data.containsKey('user_id')) {
      context.handle(_userIdMeta,
          userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta));
    }
    if (data.containsKey('token')) {
      context.handle(
          _tokenMeta, token.isAcceptableOrUnknown(data['token']!, _tokenMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {url};
  @override
  SyncState map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncState(
      lastSync: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_sync']),
      url: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}url'])!,
      enabled: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}enabled'])!,
      userId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}user_id']),
      token: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}token']),
    );
  }

  @override
  $SyncStatesTable createAlias(String alias) {
    return $SyncStatesTable(attachedDatabase, alias);
  }
}

class SyncState extends DataClass implements Insertable<SyncState> {
  final DateTime? lastSync;
  final String url;
  final bool enabled;
  final int? userId;
  final String? token;
  const SyncState(
      {this.lastSync,
      required this.url,
      required this.enabled,
      this.userId,
      this.token});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (!nullToAbsent || lastSync != null) {
      map['last_sync'] = Variable<DateTime>(lastSync);
    }
    map['url'] = Variable<String>(url);
    map['enabled'] = Variable<bool>(enabled);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<int>(userId);
    }
    if (!nullToAbsent || token != null) {
      map['token'] = Variable<String>(token);
    }
    return map;
  }

  SyncStatesCompanion toCompanion(bool nullToAbsent) {
    return SyncStatesCompanion(
      lastSync: lastSync == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSync),
      url: Value(url),
      enabled: Value(enabled),
      userId:
          userId == null && nullToAbsent ? const Value.absent() : Value(userId),
      token:
          token == null && nullToAbsent ? const Value.absent() : Value(token),
    );
  }

  factory SyncState.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncState(
      lastSync: serializer.fromJson<DateTime?>(json['lastSync']),
      url: serializer.fromJson<String>(json['url']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      userId: serializer.fromJson<int?>(json['userId']),
      token: serializer.fromJson<String?>(json['token']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'lastSync': serializer.toJson<DateTime?>(lastSync),
      'url': serializer.toJson<String>(url),
      'enabled': serializer.toJson<bool>(enabled),
      'userId': serializer.toJson<int?>(userId),
      'token': serializer.toJson<String?>(token),
    };
  }

  SyncState copyWith(
          {Value<DateTime?> lastSync = const Value.absent(),
          String? url,
          bool? enabled,
          Value<int?> userId = const Value.absent(),
          Value<String?> token = const Value.absent()}) =>
      SyncState(
        lastSync: lastSync.present ? lastSync.value : this.lastSync,
        url: url ?? this.url,
        enabled: enabled ?? this.enabled,
        userId: userId.present ? userId.value : this.userId,
        token: token.present ? token.value : this.token,
      );
  SyncState copyWithCompanion(SyncStatesCompanion data) {
    return SyncState(
      lastSync: data.lastSync.present ? data.lastSync.value : this.lastSync,
      url: data.url.present ? data.url.value : this.url,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      userId: data.userId.present ? data.userId.value : this.userId,
      token: data.token.present ? data.token.value : this.token,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncState(')
          ..write('lastSync: $lastSync, ')
          ..write('url: $url, ')
          ..write('enabled: $enabled, ')
          ..write('userId: $userId, ')
          ..write('token: $token')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(lastSync, url, enabled, userId, token);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncState &&
          other.lastSync == this.lastSync &&
          other.url == this.url &&
          other.enabled == this.enabled &&
          other.userId == this.userId &&
          other.token == this.token);
}

class SyncStatesCompanion extends UpdateCompanion<SyncState> {
  final Value<DateTime?> lastSync;
  final Value<String> url;
  final Value<bool> enabled;
  final Value<int?> userId;
  final Value<String?> token;
  final Value<int> rowid;
  const SyncStatesCompanion({
    this.lastSync = const Value.absent(),
    this.url = const Value.absent(),
    this.enabled = const Value.absent(),
    this.userId = const Value.absent(),
    this.token = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncStatesCompanion.insert({
    this.lastSync = const Value.absent(),
    required String url,
    this.enabled = const Value.absent(),
    this.userId = const Value.absent(),
    this.token = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : url = Value(url);
  static Insertable<SyncState> custom({
    Expression<DateTime>? lastSync,
    Expression<String>? url,
    Expression<bool>? enabled,
    Expression<int>? userId,
    Expression<String>? token,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (lastSync != null) 'last_sync': lastSync,
      if (url != null) 'url': url,
      if (enabled != null) 'enabled': enabled,
      if (userId != null) 'user_id': userId,
      if (token != null) 'token': token,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncStatesCompanion copyWith(
      {Value<DateTime?>? lastSync,
      Value<String>? url,
      Value<bool>? enabled,
      Value<int?>? userId,
      Value<String?>? token,
      Value<int>? rowid}) {
    return SyncStatesCompanion(
      lastSync: lastSync ?? this.lastSync,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
      userId: userId ?? this.userId,
      token: token ?? this.token,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (lastSync.present) {
      map['last_sync'] = Variable<DateTime>(lastSync.value);
    }
    if (url.present) {
      map['url'] = Variable<String>(url.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (token.present) {
      map['token'] = Variable<String>(token.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncStatesCompanion(')
          ..write('lastSync: $lastSync, ')
          ..write('url: $url, ')
          ..write('enabled: $enabled, ')
          ..write('userId: $userId, ')
          ..write('token: $token, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DeletionsTable extends Deletions
    with TableInfo<$DeletionsTable, Deletion> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DeletionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _tableMeta = const VerificationMeta('table');
  @override
  late final GeneratedColumn<String> table = GeneratedColumn<String>(
      'table', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _deleteDateMeta =
      const VerificationMeta('deleteDate');
  @override
  late final GeneratedColumn<DateTime> deleteDate = GeneratedColumn<DateTime>(
      'delete_date', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [id, table, syncIdHash, deleteDate];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'deletions';
  @override
  VerificationContext validateIntegrity(Insertable<Deletion> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('table')) {
      context.handle(
          _tableMeta, table.isAcceptableOrUnknown(data['table']!, _tableMeta));
    } else if (isInserting) {
      context.missing(_tableMeta);
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    } else if (isInserting) {
      context.missing(_syncIdHashMeta);
    }
    if (data.containsKey('delete_date')) {
      context.handle(
          _deleteDateMeta,
          deleteDate.isAcceptableOrUnknown(
              data['delete_date']!, _deleteDateMeta));
    } else if (isInserting) {
      context.missing(_deleteDateMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Deletion map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Deletion(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      table: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}table'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      deleteDate: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}delete_date'])!,
    );
  }

  @override
  $DeletionsTable createAlias(String alias) {
    return $DeletionsTable(attachedDatabase, alias);
  }
}

class Deletion extends DataClass implements Insertable<Deletion> {
  final int id;
  final String table;
  final String syncIdHash;
  final DateTime deleteDate;
  const Deletion(
      {required this.id,
      required this.table,
      required this.syncIdHash,
      required this.deleteDate});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['table'] = Variable<String>(table);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['delete_date'] = Variable<DateTime>(deleteDate);
    return map;
  }

  DeletionsCompanion toCompanion(bool nullToAbsent) {
    return DeletionsCompanion(
      id: Value(id),
      table: Value(table),
      syncIdHash: Value(syncIdHash),
      deleteDate: Value(deleteDate),
    );
  }

  factory Deletion.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Deletion(
      id: serializer.fromJson<int>(json['id']),
      table: serializer.fromJson<String>(json['table']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      deleteDate: serializer.fromJson<DateTime>(json['deleteDate']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'table': serializer.toJson<String>(table),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'deleteDate': serializer.toJson<DateTime>(deleteDate),
    };
  }

  Deletion copyWith(
          {int? id, String? table, String? syncIdHash, DateTime? deleteDate}) =>
      Deletion(
        id: id ?? this.id,
        table: table ?? this.table,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        deleteDate: deleteDate ?? this.deleteDate,
      );
  Deletion copyWithCompanion(DeletionsCompanion data) {
    return Deletion(
      id: data.id.present ? data.id.value : this.id,
      table: data.table.present ? data.table.value : this.table,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      deleteDate:
          data.deleteDate.present ? data.deleteDate.value : this.deleteDate,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Deletion(')
          ..write('id: $id, ')
          ..write('table: $table, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('deleteDate: $deleteDate')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, table, syncIdHash, deleteDate);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Deletion &&
          other.id == this.id &&
          other.table == this.table &&
          other.syncIdHash == this.syncIdHash &&
          other.deleteDate == this.deleteDate);
}

class DeletionsCompanion extends UpdateCompanion<Deletion> {
  final Value<int> id;
  final Value<String> table;
  final Value<String> syncIdHash;
  final Value<DateTime> deleteDate;
  const DeletionsCompanion({
    this.id = const Value.absent(),
    this.table = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.deleteDate = const Value.absent(),
  });
  DeletionsCompanion.insert({
    this.id = const Value.absent(),
    required String table,
    required String syncIdHash,
    required DateTime deleteDate,
  })  : table = Value(table),
        syncIdHash = Value(syncIdHash),
        deleteDate = Value(deleteDate);
  static Insertable<Deletion> custom({
    Expression<int>? id,
    Expression<String>? table,
    Expression<String>? syncIdHash,
    Expression<DateTime>? deleteDate,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (table != null) 'table': table,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (deleteDate != null) 'delete_date': deleteDate,
    });
  }

  DeletionsCompanion copyWith(
      {Value<int>? id,
      Value<String>? table,
      Value<String>? syncIdHash,
      Value<DateTime>? deleteDate}) {
    return DeletionsCompanion(
      id: id ?? this.id,
      table: table ?? this.table,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      deleteDate: deleteDate ?? this.deleteDate,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (table.present) {
      map['table'] = Variable<String>(table.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (deleteDate.present) {
      map['delete_date'] = Variable<DateTime>(deleteDate.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DeletionsCompanion(')
          ..write('id: $id, ')
          ..write('table: $table, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('deleteDate: $deleteDate')
          ..write(')'))
        .toString();
  }
}

class $ToDosTable extends ToDos with TableInfo<$ToDosTable, ToDo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ToDosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _isDoneMeta = const VerificationMeta('isDone');
  @override
  late final GeneratedColumn<bool> isDone = GeneratedColumn<bool>(
      'is_done', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_done" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns =>
      [id, lastChange, syncIdHash, title, description, isDone];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'to_dos';
  @override
  VerificationContext validateIntegrity(Insertable<ToDo> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('is_done')) {
      context.handle(_isDoneMeta,
          isDone.isAcceptableOrUnknown(data['is_done']!, _isDoneMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ToDo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ToDo(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      isDone: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_done'])!,
    );
  }

  @override
  $ToDosTable createAlias(String alias) {
    return $ToDosTable(attachedDatabase, alias);
  }
}

class ToDo extends DataClass implements Insertable<ToDo> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final String title;
  final String description;
  final bool isDone;
  const ToDo(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.title,
      required this.description,
      required this.isDone});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['title'] = Variable<String>(title);
    map['description'] = Variable<String>(description);
    map['is_done'] = Variable<bool>(isDone);
    return map;
  }

  ToDosCompanion toCompanion(bool nullToAbsent) {
    return ToDosCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      title: Value(title),
      description: Value(description),
      isDone: Value(isDone),
    );
  }

  factory ToDo.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ToDo(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String>(json['description']),
      isDone: serializer.fromJson<bool>(json['isDone']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String>(description),
      'isDone': serializer.toJson<bool>(isDone),
    };
  }

  ToDo copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          String? title,
          String? description,
          bool? isDone}) =>
      ToDo(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        title: title ?? this.title,
        description: description ?? this.description,
        isDone: isDone ?? this.isDone,
      );
  ToDo copyWithCompanion(ToDosCompanion data) {
    return ToDo(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      title: data.title.present ? data.title.value : this.title,
      description:
          data.description.present ? data.description.value : this.description,
      isDone: data.isDone.present ? data.isDone.value : this.isDone,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ToDo(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isDone: $isDone')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, lastChange, syncIdHash, title, description, isDone);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ToDo &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.title == this.title &&
          other.description == this.description &&
          other.isDone == this.isDone);
}

class ToDosCompanion extends UpdateCompanion<ToDo> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<String> title;
  final Value<String> description;
  final Value<bool> isDone;
  const ToDosCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.isDone = const Value.absent(),
  });
  ToDosCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    required String title,
    this.description = const Value.absent(),
    this.isDone = const Value.absent(),
  }) : title = Value(title);
  static Insertable<ToDo> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<String>? title,
    Expression<String>? description,
    Expression<bool>? isDone,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (isDone != null) 'is_done': isDone,
    });
  }

  ToDosCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<String>? title,
      Value<String>? description,
      Value<bool>? isDone}) {
    return ToDosCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      title: title ?? this.title,
      description: description ?? this.description,
      isDone: isDone ?? this.isDone,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (isDone.present) {
      map['is_done'] = Variable<bool>(isDone.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ToDosCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isDone: $isDone')
          ..write(')'))
        .toString();
  }
}

class $RecordingToDosTable extends RecordingToDos
    with TableInfo<$RecordingToDosTable, RecordingToDo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RecordingToDosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _recordingIdMeta =
      const VerificationMeta('recordingId');
  @override
  late final GeneratedColumn<int> recordingId = GeneratedColumn<int>(
      'recording_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES recordings (id) ON DELETE CASCADE'));
  static const VerificationMeta _toDoIdMeta = const VerificationMeta('toDoId');
  @override
  late final GeneratedColumn<int> toDoId = GeneratedColumn<int>(
      'to_do_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES to_dos (id) ON DELETE CASCADE'));
  @override
  List<GeneratedColumn> get $columns =>
      [id, lastChange, syncIdHash, recordingId, toDoId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'recording_to_dos';
  @override
  VerificationContext validateIntegrity(Insertable<RecordingToDo> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    }
    if (data.containsKey('recording_id')) {
      context.handle(
          _recordingIdMeta,
          recordingId.isAcceptableOrUnknown(
              data['recording_id']!, _recordingIdMeta));
    } else if (isInserting) {
      context.missing(_recordingIdMeta);
    }
    if (data.containsKey('to_do_id')) {
      context.handle(_toDoIdMeta,
          toDoId.isAcceptableOrUnknown(data['to_do_id']!, _toDoIdMeta));
    } else if (isInserting) {
      context.missing(_toDoIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {recordingId, toDoId},
      ];
  @override
  RecordingToDo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RecordingToDo(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      recordingId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}recording_id'])!,
      toDoId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}to_do_id'])!,
    );
  }

  @override
  $RecordingToDosTable createAlias(String alias) {
    return $RecordingToDosTable(attachedDatabase, alias);
  }
}

class RecordingToDo extends DataClass implements Insertable<RecordingToDo> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int recordingId;
  final int toDoId;
  const RecordingToDo(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.recordingId,
      required this.toDoId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['recording_id'] = Variable<int>(recordingId);
    map['to_do_id'] = Variable<int>(toDoId);
    return map;
  }

  RecordingToDosCompanion toCompanion(bool nullToAbsent) {
    return RecordingToDosCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      recordingId: Value(recordingId),
      toDoId: Value(toDoId),
    );
  }

  factory RecordingToDo.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RecordingToDo(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      recordingId: serializer.fromJson<int>(json['recordingId']),
      toDoId: serializer.fromJson<int>(json['toDoId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'recordingId': serializer.toJson<int>(recordingId),
      'toDoId': serializer.toJson<int>(toDoId),
    };
  }

  RecordingToDo copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          int? recordingId,
          int? toDoId}) =>
      RecordingToDo(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        recordingId: recordingId ?? this.recordingId,
        toDoId: toDoId ?? this.toDoId,
      );
  RecordingToDo copyWithCompanion(RecordingToDosCompanion data) {
    return RecordingToDo(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      recordingId:
          data.recordingId.present ? data.recordingId.value : this.recordingId,
      toDoId: data.toDoId.present ? data.toDoId.value : this.toDoId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RecordingToDo(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('recordingId: $recordingId, ')
          ..write('toDoId: $toDoId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, lastChange, syncIdHash, recordingId, toDoId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RecordingToDo &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.recordingId == this.recordingId &&
          other.toDoId == this.toDoId);
}

class RecordingToDosCompanion extends UpdateCompanion<RecordingToDo> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int> recordingId;
  final Value<int> toDoId;
  const RecordingToDosCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.recordingId = const Value.absent(),
    this.toDoId = const Value.absent(),
  });
  RecordingToDosCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    required int recordingId,
    required int toDoId,
  })  : recordingId = Value(recordingId),
        toDoId = Value(toDoId);
  static Insertable<RecordingToDo> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? recordingId,
    Expression<int>? toDoId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (recordingId != null) 'recording_id': recordingId,
      if (toDoId != null) 'to_do_id': toDoId,
    });
  }

  RecordingToDosCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int>? recordingId,
      Value<int>? toDoId}) {
    return RecordingToDosCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      recordingId: recordingId ?? this.recordingId,
      toDoId: toDoId ?? this.toDoId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (recordingId.present) {
      map['recording_id'] = Variable<int>(recordingId.value);
    }
    if (toDoId.present) {
      map['to_do_id'] = Variable<int>(toDoId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecordingToDosCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('recordingId: $recordingId, ')
          ..write('toDoId: $toDoId')
          ..write(')'))
        .toString();
  }
}

class $TimeblockToDosTable extends TimeblockToDos
    with TableInfo<$TimeblockToDosTable, TimeblockToDo> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TimeblockToDosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _lastChangeMeta =
      const VerificationMeta('lastChange');
  @override
  late final GeneratedColumn<DateTime> lastChange = GeneratedColumn<DateTime>(
      'last_change', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _syncIdHashMeta =
      const VerificationMeta('syncIdHash');
  @override
  late final GeneratedColumn<String> syncIdHash = GeneratedColumn<String>(
      'sync_id_hash', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _timeblockIdMeta =
      const VerificationMeta('timeblockId');
  @override
  late final GeneratedColumn<int> timeblockId = GeneratedColumn<int>(
      'timeblock_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES timeblocks (id) ON DELETE CASCADE'));
  static const VerificationMeta _toDoIdMeta = const VerificationMeta('toDoId');
  @override
  late final GeneratedColumn<int> toDoId = GeneratedColumn<int>(
      'to_do_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES to_dos (id) ON DELETE CASCADE'));
  @override
  List<GeneratedColumn> get $columns =>
      [id, lastChange, syncIdHash, timeblockId, toDoId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'timeblock_to_dos';
  @override
  VerificationContext validateIntegrity(Insertable<TimeblockToDo> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('last_change')) {
      context.handle(
          _lastChangeMeta,
          lastChange.isAcceptableOrUnknown(
              data['last_change']!, _lastChangeMeta));
    }
    if (data.containsKey('sync_id_hash')) {
      context.handle(
          _syncIdHashMeta,
          syncIdHash.isAcceptableOrUnknown(
              data['sync_id_hash']!, _syncIdHashMeta));
    }
    if (data.containsKey('timeblock_id')) {
      context.handle(
          _timeblockIdMeta,
          timeblockId.isAcceptableOrUnknown(
              data['timeblock_id']!, _timeblockIdMeta));
    } else if (isInserting) {
      context.missing(_timeblockIdMeta);
    }
    if (data.containsKey('to_do_id')) {
      context.handle(_toDoIdMeta,
          toDoId.isAcceptableOrUnknown(data['to_do_id']!, _toDoIdMeta));
    } else if (isInserting) {
      context.missing(_toDoIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {timeblockId, toDoId},
      ];
  @override
  TimeblockToDo map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TimeblockToDo(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      timeblockId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}timeblock_id'])!,
      toDoId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}to_do_id'])!,
    );
  }

  @override
  $TimeblockToDosTable createAlias(String alias) {
    return $TimeblockToDosTable(attachedDatabase, alias);
  }
}

class TimeblockToDo extends DataClass implements Insertable<TimeblockToDo> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int timeblockId;
  final int toDoId;
  const TimeblockToDo(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      required this.timeblockId,
      required this.toDoId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    map['timeblock_id'] = Variable<int>(timeblockId);
    map['to_do_id'] = Variable<int>(toDoId);
    return map;
  }

  TimeblockToDosCompanion toCompanion(bool nullToAbsent) {
    return TimeblockToDosCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      timeblockId: Value(timeblockId),
      toDoId: Value(toDoId),
    );
  }

  factory TimeblockToDo.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TimeblockToDo(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      timeblockId: serializer.fromJson<int>(json['timeblockId']),
      toDoId: serializer.fromJson<int>(json['toDoId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'timeblockId': serializer.toJson<int>(timeblockId),
      'toDoId': serializer.toJson<int>(toDoId),
    };
  }

  TimeblockToDo copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          int? timeblockId,
          int? toDoId}) =>
      TimeblockToDo(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        timeblockId: timeblockId ?? this.timeblockId,
        toDoId: toDoId ?? this.toDoId,
      );
  TimeblockToDo copyWithCompanion(TimeblockToDosCompanion data) {
    return TimeblockToDo(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      timeblockId:
          data.timeblockId.present ? data.timeblockId.value : this.timeblockId,
      toDoId: data.toDoId.present ? data.toDoId.value : this.toDoId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TimeblockToDo(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('timeblockId: $timeblockId, ')
          ..write('toDoId: $toDoId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, lastChange, syncIdHash, timeblockId, toDoId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimeblockToDo &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.timeblockId == this.timeblockId &&
          other.toDoId == this.toDoId);
}

class TimeblockToDosCompanion extends UpdateCompanion<TimeblockToDo> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int> timeblockId;
  final Value<int> toDoId;
  const TimeblockToDosCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.timeblockId = const Value.absent(),
    this.toDoId = const Value.absent(),
  });
  TimeblockToDosCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    required int timeblockId,
    required int toDoId,
  })  : timeblockId = Value(timeblockId),
        toDoId = Value(toDoId);
  static Insertable<TimeblockToDo> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? timeblockId,
    Expression<int>? toDoId,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (timeblockId != null) 'timeblock_id': timeblockId,
      if (toDoId != null) 'to_do_id': toDoId,
    });
  }

  TimeblockToDosCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int>? timeblockId,
      Value<int>? toDoId}) {
    return TimeblockToDosCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      timeblockId: timeblockId ?? this.timeblockId,
      toDoId: toDoId ?? this.toDoId,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lastChange.present) {
      map['last_change'] = Variable<DateTime>(lastChange.value);
    }
    if (syncIdHash.present) {
      map['sync_id_hash'] = Variable<String>(syncIdHash.value);
    }
    if (timeblockId.present) {
      map['timeblock_id'] = Variable<int>(timeblockId.value);
    }
    if (toDoId.present) {
      map['to_do_id'] = Variable<int>(toDoId.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimeblockToDosCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('timeblockId: $timeblockId, ')
          ..write('toDoId: $toDoId')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final Trigger projectsBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS projects_before_update BEFORE UPDATE ON projects BEGIN UPDATE projects SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id;END',
      'projects_before_update');
  late final $TimeblocksTable timeblocks = $TimeblocksTable(this);
  late final Trigger timeblocksBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS timeblocks_before_update BEFORE UPDATE ON timeblocks BEGIN UPDATE timeblocks SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id;END',
      'timeblocks_before_update');
  late final $RecordingsTable recordings = $RecordingsTable(this);
  late final Trigger recordingsBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS recordings_before_update BEFORE UPDATE ON recordings BEGIN UPDATE recordings SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id;END',
      'recordings_before_update');
  late final $SyncStatesTable syncStates = $SyncStatesTable(this);
  late final $DeletionsTable deletions = $DeletionsTable(this);
  late final $ToDosTable toDos = $ToDosTable(this);
  late final $RecordingToDosTable recordingToDos = $RecordingToDosTable(this);
  late final $TimeblockToDosTable timeblockToDos = $TimeblockToDosTable(this);
  late final RecordingDao recordingDao = RecordingDao(this as AppDatabase);
  late final TimeblockDao timeblockDao = TimeblockDao(this as AppDatabase);
  late final ProjectDao projectDao = ProjectDao(this as AppDatabase);
  late final SyncStateDao syncStateDao = SyncStateDao(this as AppDatabase);
  late final DeletionDao deletionDao = DeletionDao(this as AppDatabase);
  late final ToDoDao toDoDao = ToDoDao(this as AppDatabase);
  late final RecordingToDoDao recordingToDoDao =
      RecordingToDoDao(this as AppDatabase);
  late final TimeblockToDoDao timeblockToDoDao =
      TimeblockToDoDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        projects,
        projectsBeforeUpdate,
        timeblocks,
        timeblocksBeforeUpdate,
        recordings,
        recordingsBeforeUpdate,
        syncStates,
        deletions,
        toDos,
        recordingToDos,
        timeblockToDos
      ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules(
        [
          WritePropagation(
            on: TableUpdateQuery.onTableName('projects',
                limitUpdateKind: UpdateKind.update),
            result: [
              TableUpdate('projects', kind: UpdateKind.update),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('timeblocks',
                limitUpdateKind: UpdateKind.update),
            result: [
              TableUpdate('timeblocks', kind: UpdateKind.update),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('recordings',
                limitUpdateKind: UpdateKind.update),
            result: [
              TableUpdate('recordings', kind: UpdateKind.update),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('recordings',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('recording_to_dos', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('to_dos',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('recording_to_dos', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('timeblocks',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('timeblock_to_dos', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('to_dos',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('timeblock_to_dos', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
}

typedef $$ProjectsTableCreateCompanionBuilder = ProjectsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  required String name,
  required Color color,
});
typedef $$ProjectsTableUpdateCompanionBuilder = ProjectsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<String> name,
  Value<Color> color,
});

final class $$ProjectsTableReferences
    extends BaseReferences<_$AppDatabase, $ProjectsTable, Project> {
  $$ProjectsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$TimeblocksTable, List<Timeblock>>
      _timeblocksRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.timeblocks,
              aliasName: 'projects__id__timeblocks__project_id');

  $$TimeblocksTableProcessedTableManager get timeblocksRefs {
    final manager = $$TimeblocksTableTableManager($_db, $_db.timeblocks)
        .filter((f) => f.projectId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_timeblocksRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$RecordingsTable, List<Recording>>
      _recordingsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.recordings,
              aliasName: 'projects__id__recordings__project_id');

  $$RecordingsTableProcessedTableManager get recordingsRefs {
    final manager = $$RecordingsTableTableManager($_db, $_db.recordings)
        .filter((f) => f.projectId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_recordingsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ProjectsTableFilterComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Color, Color, int> get color =>
      $composableBuilder(
          column: $table.color,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  Expression<bool> timeblocksRefs(
      Expression<bool> Function($$TimeblocksTableFilterComposer f) f) {
    final $$TimeblocksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblocks,
        getReferencedColumn: (t) => t.projectId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblocksTableFilterComposer(
              $db: $db,
              $table: $db.timeblocks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> recordingsRefs(
      Expression<bool> Function($$RecordingsTableFilterComposer f) f) {
    final $$RecordingsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordings,
        getReferencedColumn: (t) => t.projectId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingsTableFilterComposer(
              $db: $db,
              $table: $db.recordings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ProjectsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get color => $composableBuilder(
      column: $table.color, builder: (column) => ColumnOrderings(column));
}

class $$ProjectsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProjectsTable> {
  $$ProjectsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Color, int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  Expression<T> timeblocksRefs<T extends Object>(
      Expression<T> Function($$TimeblocksTableAnnotationComposer a) f) {
    final $$TimeblocksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblocks,
        getReferencedColumn: (t) => t.projectId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblocksTableAnnotationComposer(
              $db: $db,
              $table: $db.timeblocks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> recordingsRefs<T extends Object>(
      Expression<T> Function($$RecordingsTableAnnotationComposer a) f) {
    final $$RecordingsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordings,
        getReferencedColumn: (t) => t.projectId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingsTableAnnotationComposer(
              $db: $db,
              $table: $db.recordings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ProjectsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ProjectsTable,
    Project,
    $$ProjectsTableFilterComposer,
    $$ProjectsTableOrderingComposer,
    $$ProjectsTableAnnotationComposer,
    $$ProjectsTableCreateCompanionBuilder,
    $$ProjectsTableUpdateCompanionBuilder,
    (Project, $$ProjectsTableReferences),
    Project,
    PrefetchHooks Function({bool timeblocksRefs, bool recordingsRefs})> {
  $$ProjectsTableTableManager(_$AppDatabase db, $ProjectsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProjectsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProjectsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProjectsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<Color> color = const Value.absent(),
          }) =>
              ProjectsCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            name: name,
            color: color,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            required String name,
            required Color color,
          }) =>
              ProjectsCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            name: name,
            color: color,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$ProjectsTable, Project>(table),
                    $$ProjectsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {timeblocksRefs = false, recordingsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (timeblocksRefs) db.timeblocks,
                if (recordingsRefs) db.recordings
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (timeblocksRefs)
                    await $_getPrefetchedData<Project, $ProjectsTable,
                            Timeblock>(
                        currentTable: table,
                        referencedTable:
                            $$ProjectsTableReferences._timeblocksRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProjectsTableReferences(db, table, p0)
                                .timeblocksRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.projectId == item.id),
                        typedResults: items),
                  if (recordingsRefs)
                    await $_getPrefetchedData<Project, $ProjectsTable,
                            Recording>(
                        currentTable: table,
                        referencedTable:
                            $$ProjectsTableReferences._recordingsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProjectsTableReferences(db, table, p0)
                                .recordingsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.projectId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ProjectsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ProjectsTable,
    Project,
    $$ProjectsTableFilterComposer,
    $$ProjectsTableOrderingComposer,
    $$ProjectsTableAnnotationComposer,
    $$ProjectsTableCreateCompanionBuilder,
    $$ProjectsTableUpdateCompanionBuilder,
    (Project, $$ProjectsTableReferences),
    Project,
    PrefetchHooks Function({bool timeblocksRefs, bool recordingsRefs})>;
typedef $$TimeblocksTableCreateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<String> title,
  required DateTime date,
  required DateTime startTime,
  required DateTime endTime,
  required String recurrence,
  Value<DateTime?> endRecurrence,
  required Color color,
  required int projectId,
  Value<String?> overrideFor,
  Value<bool?> overrideDeletion,
});
typedef $$TimeblocksTableUpdateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<String> title,
  Value<DateTime> date,
  Value<DateTime> startTime,
  Value<DateTime> endTime,
  Value<String> recurrence,
  Value<DateTime?> endRecurrence,
  Value<Color> color,
  Value<int> projectId,
  Value<String?> overrideFor,
  Value<bool?> overrideDeletion,
});

final class $$TimeblocksTableReferences
    extends BaseReferences<_$AppDatabase, $TimeblocksTable, Timeblock> {
  $$TimeblocksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProjectsTable _projectIdTable(_$AppDatabase db) =>
      db.projects.createAlias('timeblocks__project_id__projects__id');

  $$ProjectsTableProcessedTableManager get projectId {
    final $_column = $_itemColumn<int>('project_id')!;

    final manager = $$ProjectsTableTableManager($_db, $_db.projects)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_projectIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$TimeblockToDosTable, List<TimeblockToDo>>
      _timeblockToDosRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.timeblockToDos,
              aliasName: 'timeblocks__id__timeblock_to_dos__timeblock_id');

  $$TimeblockToDosTableProcessedTableManager get timeblockToDosRefs {
    final manager = $$TimeblockToDosTableTableManager($_db, $_db.timeblockToDos)
        .filter((f) => f.timeblockId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_timeblockToDosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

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

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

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

  ColumnFilters<DateTime> get endRecurrence => $composableBuilder(
      column: $table.endRecurrence, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Color, Color, int> get color =>
      $composableBuilder(
          column: $table.color,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get overrideDeletion => $composableBuilder(
      column: $table.overrideDeletion,
      builder: (column) => ColumnFilters(column));

  $$ProjectsTableFilterComposer get projectId {
    final $$ProjectsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableFilterComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> timeblockToDosRefs(
      Expression<bool> Function($$TimeblockToDosTableFilterComposer f) f) {
    final $$TimeblockToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblockToDos,
        getReferencedColumn: (t) => t.timeblockId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblockToDosTableFilterComposer(
              $db: $db,
              $table: $db.timeblockToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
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

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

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

  ColumnOrderings<DateTime> get endRecurrence => $composableBuilder(
      column: $table.endRecurrence,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get color => $composableBuilder(
      column: $table.color, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get overrideDeletion => $composableBuilder(
      column: $table.overrideDeletion,
      builder: (column) => ColumnOrderings(column));

  $$ProjectsTableOrderingComposer get projectId {
    final $$ProjectsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableOrderingComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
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

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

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

  GeneratedColumn<DateTime> get endRecurrence => $composableBuilder(
      column: $table.endRecurrence, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Color, int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => column);

  GeneratedColumn<bool> get overrideDeletion => $composableBuilder(
      column: $table.overrideDeletion, builder: (column) => column);

  $$ProjectsTableAnnotationComposer get projectId {
    final $$ProjectsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableAnnotationComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> timeblockToDosRefs<T extends Object>(
      Expression<T> Function($$TimeblockToDosTableAnnotationComposer a) f) {
    final $$TimeblockToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblockToDos,
        getReferencedColumn: (t) => t.timeblockId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblockToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.timeblockToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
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
    (Timeblock, $$TimeblocksTableReferences),
    Timeblock,
    PrefetchHooks Function({bool projectId, bool timeblockToDosRefs})> {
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
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<DateTime> startTime = const Value.absent(),
            Value<DateTime> endTime = const Value.absent(),
            Value<String> recurrence = const Value.absent(),
            Value<DateTime?> endRecurrence = const Value.absent(),
            Value<Color> color = const Value.absent(),
            Value<int> projectId = const Value.absent(),
            Value<String?> overrideFor = const Value.absent(),
            Value<bool?> overrideDeletion = const Value.absent(),
          }) =>
              TimeblocksCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            title: title,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            endRecurrence: endRecurrence,
            color: color,
            projectId: projectId,
            overrideFor: overrideFor,
            overrideDeletion: overrideDeletion,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<String> title = const Value.absent(),
            required DateTime date,
            required DateTime startTime,
            required DateTime endTime,
            required String recurrence,
            Value<DateTime?> endRecurrence = const Value.absent(),
            required Color color,
            required int projectId,
            Value<String?> overrideFor = const Value.absent(),
            Value<bool?> overrideDeletion = const Value.absent(),
          }) =>
              TimeblocksCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            title: title,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            endRecurrence: endRecurrence,
            color: color,
            projectId: projectId,
            overrideFor: overrideFor,
            overrideDeletion: overrideDeletion,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$TimeblocksTable, Timeblock>(table),
                    $$TimeblocksTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {projectId = false, timeblockToDosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (timeblockToDosRefs) db.timeblockToDos
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (projectId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.projectId,
                    referencedTable:
                        $$TimeblocksTableReferences._projectIdTable(db),
                    referencedColumn:
                        $$TimeblocksTableReferences._projectIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (timeblockToDosRefs)
                    await $_getPrefetchedData<Timeblock, $TimeblocksTable,
                            TimeblockToDo>(
                        currentTable: table,
                        referencedTable: $$TimeblocksTableReferences
                            ._timeblockToDosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$TimeblocksTableReferences(db, table, p0)
                                .timeblockToDosRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.timeblockId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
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
    (Timeblock, $$TimeblocksTableReferences),
    Timeblock,
    PrefetchHooks Function({bool projectId, bool timeblockToDosRefs})>;
typedef $$RecordingsTableCreateCompanionBuilder = RecordingsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  required int projectId,
  required DateTime date,
  required DateTime startTime,
  Value<DateTime?> endTime,
});
typedef $$RecordingsTableUpdateCompanionBuilder = RecordingsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int> projectId,
  Value<DateTime> date,
  Value<DateTime> startTime,
  Value<DateTime?> endTime,
});

final class $$RecordingsTableReferences
    extends BaseReferences<_$AppDatabase, $RecordingsTable, Recording> {
  $$RecordingsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProjectsTable _projectIdTable(_$AppDatabase db) =>
      db.projects.createAlias('recordings__project_id__projects__id');

  $$ProjectsTableProcessedTableManager get projectId {
    final $_column = $_itemColumn<int>('project_id')!;

    final manager = $$ProjectsTableTableManager($_db, $_db.projects)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_projectIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$RecordingToDosTable, List<RecordingToDo>>
      _recordingToDosRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.recordingToDos,
              aliasName: 'recordings__id__recording_to_dos__recording_id');

  $$RecordingToDosTableProcessedTableManager get recordingToDosRefs {
    final manager = $$RecordingToDosTableTableManager($_db, $_db.recordingToDos)
        .filter((f) => f.recordingId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_recordingToDosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$RecordingsTableFilterComposer
    extends Composer<_$AppDatabase, $RecordingsTable> {
  $$RecordingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnFilters(column));

  $$ProjectsTableFilterComposer get projectId {
    final $$ProjectsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableFilterComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> recordingToDosRefs(
      Expression<bool> Function($$RecordingToDosTableFilterComposer f) f) {
    final $$RecordingToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordingToDos,
        getReferencedColumn: (t) => t.recordingId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingToDosTableFilterComposer(
              $db: $db,
              $table: $db.recordingToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$RecordingsTableOrderingComposer
    extends Composer<_$AppDatabase, $RecordingsTable> {
  $$RecordingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnOrderings(column));

  $$ProjectsTableOrderingComposer get projectId {
    final $$ProjectsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableOrderingComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$RecordingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RecordingsTable> {
  $$RecordingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  GeneratedColumn<DateTime> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<DateTime> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumn<DateTime> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  $$ProjectsTableAnnotationComposer get projectId {
    final $$ProjectsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.projectId,
        referencedTable: $db.projects,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProjectsTableAnnotationComposer(
              $db: $db,
              $table: $db.projects,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> recordingToDosRefs<T extends Object>(
      Expression<T> Function($$RecordingToDosTableAnnotationComposer a) f) {
    final $$RecordingToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordingToDos,
        getReferencedColumn: (t) => t.recordingId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.recordingToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$RecordingsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $RecordingsTable,
    Recording,
    $$RecordingsTableFilterComposer,
    $$RecordingsTableOrderingComposer,
    $$RecordingsTableAnnotationComposer,
    $$RecordingsTableCreateCompanionBuilder,
    $$RecordingsTableUpdateCompanionBuilder,
    (Recording, $$RecordingsTableReferences),
    Recording,
    PrefetchHooks Function({bool projectId, bool recordingToDosRefs})> {
  $$RecordingsTableTableManager(_$AppDatabase db, $RecordingsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RecordingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RecordingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RecordingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int> projectId = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<DateTime> startTime = const Value.absent(),
            Value<DateTime?> endTime = const Value.absent(),
          }) =>
              RecordingsCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            projectId: projectId,
            date: date,
            startTime: startTime,
            endTime: endTime,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            required int projectId,
            required DateTime date,
            required DateTime startTime,
            Value<DateTime?> endTime = const Value.absent(),
          }) =>
              RecordingsCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            projectId: projectId,
            date: date,
            startTime: startTime,
            endTime: endTime,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$RecordingsTable, Recording>(table),
                    $$RecordingsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {projectId = false, recordingToDosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (recordingToDosRefs) db.recordingToDos
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (projectId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.projectId,
                    referencedTable:
                        $$RecordingsTableReferences._projectIdTable(db),
                    referencedColumn:
                        $$RecordingsTableReferences._projectIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (recordingToDosRefs)
                    await $_getPrefetchedData<Recording, $RecordingsTable,
                            RecordingToDo>(
                        currentTable: table,
                        referencedTable: $$RecordingsTableReferences
                            ._recordingToDosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$RecordingsTableReferences(db, table, p0)
                                .recordingToDosRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.recordingId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$RecordingsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $RecordingsTable,
    Recording,
    $$RecordingsTableFilterComposer,
    $$RecordingsTableOrderingComposer,
    $$RecordingsTableAnnotationComposer,
    $$RecordingsTableCreateCompanionBuilder,
    $$RecordingsTableUpdateCompanionBuilder,
    (Recording, $$RecordingsTableReferences),
    Recording,
    PrefetchHooks Function({bool projectId, bool recordingToDosRefs})>;
typedef $$SyncStatesTableCreateCompanionBuilder = SyncStatesCompanion Function({
  Value<DateTime?> lastSync,
  required String url,
  Value<bool> enabled,
  Value<int?> userId,
  Value<String?> token,
  Value<int> rowid,
});
typedef $$SyncStatesTableUpdateCompanionBuilder = SyncStatesCompanion Function({
  Value<DateTime?> lastSync,
  Value<String> url,
  Value<bool> enabled,
  Value<int?> userId,
  Value<String?> token,
  Value<int> rowid,
});

class $$SyncStatesTableFilterComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<DateTime> get lastSync => $composableBuilder(
      column: $table.lastSync, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get url => $composableBuilder(
      column: $table.url, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get enabled => $composableBuilder(
      column: $table.enabled, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get token => $composableBuilder(
      column: $table.token, builder: (column) => ColumnFilters(column));
}

class $$SyncStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<DateTime> get lastSync => $composableBuilder(
      column: $table.lastSync, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get url => $composableBuilder(
      column: $table.url, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get enabled => $composableBuilder(
      column: $table.enabled, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get token => $composableBuilder(
      column: $table.token, builder: (column) => ColumnOrderings(column));
}

class $$SyncStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncStatesTable> {
  $$SyncStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<DateTime> get lastSync =>
      $composableBuilder(column: $table.lastSync, builder: (column) => column);

  GeneratedColumn<String> get url =>
      $composableBuilder(column: $table.url, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get token =>
      $composableBuilder(column: $table.token, builder: (column) => column);
}

class $$SyncStatesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SyncStatesTable,
    SyncState,
    $$SyncStatesTableFilterComposer,
    $$SyncStatesTableOrderingComposer,
    $$SyncStatesTableAnnotationComposer,
    $$SyncStatesTableCreateCompanionBuilder,
    $$SyncStatesTableUpdateCompanionBuilder,
    (SyncState, BaseReferences<_$AppDatabase, $SyncStatesTable, SyncState>),
    SyncState,
    PrefetchHooks Function()> {
  $$SyncStatesTableTableManager(_$AppDatabase db, $SyncStatesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<DateTime?> lastSync = const Value.absent(),
            Value<String> url = const Value.absent(),
            Value<bool> enabled = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<String?> token = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SyncStatesCompanion(
            lastSync: lastSync,
            url: url,
            enabled: enabled,
            userId: userId,
            token: token,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            Value<DateTime?> lastSync = const Value.absent(),
            required String url,
            Value<bool> enabled = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<String?> token = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SyncStatesCompanion.insert(
            lastSync: lastSync,
            url: url,
            enabled: enabled,
            userId: userId,
            token: token,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$SyncStatesTable, SyncState>(table),
                    BaseReferences<_$AppDatabase, $SyncStatesTable, SyncState>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SyncStatesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SyncStatesTable,
    SyncState,
    $$SyncStatesTableFilterComposer,
    $$SyncStatesTableOrderingComposer,
    $$SyncStatesTableAnnotationComposer,
    $$SyncStatesTableCreateCompanionBuilder,
    $$SyncStatesTableUpdateCompanionBuilder,
    (SyncState, BaseReferences<_$AppDatabase, $SyncStatesTable, SyncState>),
    SyncState,
    PrefetchHooks Function()>;
typedef $$DeletionsTableCreateCompanionBuilder = DeletionsCompanion Function({
  Value<int> id,
  required String table,
  required String syncIdHash,
  required DateTime deleteDate,
});
typedef $$DeletionsTableUpdateCompanionBuilder = DeletionsCompanion Function({
  Value<int> id,
  Value<String> table,
  Value<String> syncIdHash,
  Value<DateTime> deleteDate,
});

class $$DeletionsTableFilterComposer
    extends Composer<_$AppDatabase, $DeletionsTable> {
  $$DeletionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get table => $composableBuilder(
      column: $table.table, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get deleteDate => $composableBuilder(
      column: $table.deleteDate, builder: (column) => ColumnFilters(column));
}

class $$DeletionsTableOrderingComposer
    extends Composer<_$AppDatabase, $DeletionsTable> {
  $$DeletionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get table => $composableBuilder(
      column: $table.table, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get deleteDate => $composableBuilder(
      column: $table.deleteDate, builder: (column) => ColumnOrderings(column));
}

class $$DeletionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DeletionsTable> {
  $$DeletionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get table =>
      $composableBuilder(column: $table.table, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  GeneratedColumn<DateTime> get deleteDate => $composableBuilder(
      column: $table.deleteDate, builder: (column) => column);
}

class $$DeletionsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DeletionsTable,
    Deletion,
    $$DeletionsTableFilterComposer,
    $$DeletionsTableOrderingComposer,
    $$DeletionsTableAnnotationComposer,
    $$DeletionsTableCreateCompanionBuilder,
    $$DeletionsTableUpdateCompanionBuilder,
    (Deletion, BaseReferences<_$AppDatabase, $DeletionsTable, Deletion>),
    Deletion,
    PrefetchHooks Function()> {
  $$DeletionsTableTableManager(_$AppDatabase db, $DeletionsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DeletionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DeletionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DeletionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> table = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<DateTime> deleteDate = const Value.absent(),
          }) =>
              DeletionsCompanion(
            id: id,
            table: table,
            syncIdHash: syncIdHash,
            deleteDate: deleteDate,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String table,
            required String syncIdHash,
            required DateTime deleteDate,
          }) =>
              DeletionsCompanion.insert(
            id: id,
            table: table,
            syncIdHash: syncIdHash,
            deleteDate: deleteDate,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$DeletionsTable, Deletion>(table),
                    BaseReferences<_$AppDatabase, $DeletionsTable, Deletion>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$DeletionsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DeletionsTable,
    Deletion,
    $$DeletionsTableFilterComposer,
    $$DeletionsTableOrderingComposer,
    $$DeletionsTableAnnotationComposer,
    $$DeletionsTableCreateCompanionBuilder,
    $$DeletionsTableUpdateCompanionBuilder,
    (Deletion, BaseReferences<_$AppDatabase, $DeletionsTable, Deletion>),
    Deletion,
    PrefetchHooks Function()>;
typedef $$ToDosTableCreateCompanionBuilder = ToDosCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  required String title,
  Value<String> description,
  Value<bool> isDone,
});
typedef $$ToDosTableUpdateCompanionBuilder = ToDosCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<String> title,
  Value<String> description,
  Value<bool> isDone,
});

final class $$ToDosTableReferences
    extends BaseReferences<_$AppDatabase, $ToDosTable, ToDo> {
  $$ToDosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RecordingToDosTable, List<RecordingToDo>>
      _recordingToDosRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.recordingToDos,
              aliasName: 'to_dos__id__recording_to_dos__to_do_id');

  $$RecordingToDosTableProcessedTableManager get recordingToDosRefs {
    final manager = $$RecordingToDosTableTableManager($_db, $_db.recordingToDos)
        .filter((f) => f.toDoId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_recordingToDosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$TimeblockToDosTable, List<TimeblockToDo>>
      _timeblockToDosRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.timeblockToDos,
              aliasName: 'to_dos__id__timeblock_to_dos__to_do_id');

  $$TimeblockToDosTableProcessedTableManager get timeblockToDosRefs {
    final manager = $$TimeblockToDosTableTableManager($_db, $_db.timeblockToDos)
        .filter((f) => f.toDoId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_timeblockToDosRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ToDosTableFilterComposer extends Composer<_$AppDatabase, $ToDosTable> {
  $$ToDosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isDone => $composableBuilder(
      column: $table.isDone, builder: (column) => ColumnFilters(column));

  Expression<bool> recordingToDosRefs(
      Expression<bool> Function($$RecordingToDosTableFilterComposer f) f) {
    final $$RecordingToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordingToDos,
        getReferencedColumn: (t) => t.toDoId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingToDosTableFilterComposer(
              $db: $db,
              $table: $db.recordingToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> timeblockToDosRefs(
      Expression<bool> Function($$TimeblockToDosTableFilterComposer f) f) {
    final $$TimeblockToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblockToDos,
        getReferencedColumn: (t) => t.toDoId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblockToDosTableFilterComposer(
              $db: $db,
              $table: $db.timeblockToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ToDosTableOrderingComposer
    extends Composer<_$AppDatabase, $ToDosTable> {
  $$ToDosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isDone => $composableBuilder(
      column: $table.isDone, builder: (column) => ColumnOrderings(column));
}

class $$ToDosTableAnnotationComposer
    extends Composer<_$AppDatabase, $ToDosTable> {
  $$ToDosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumn<bool> get isDone =>
      $composableBuilder(column: $table.isDone, builder: (column) => column);

  Expression<T> recordingToDosRefs<T extends Object>(
      Expression<T> Function($$RecordingToDosTableAnnotationComposer a) f) {
    final $$RecordingToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.recordingToDos,
        getReferencedColumn: (t) => t.toDoId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.recordingToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> timeblockToDosRefs<T extends Object>(
      Expression<T> Function($$TimeblockToDosTableAnnotationComposer a) f) {
    final $$TimeblockToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.timeblockToDos,
        getReferencedColumn: (t) => t.toDoId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblockToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.timeblockToDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ToDosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $ToDosTable,
    ToDo,
    $$ToDosTableFilterComposer,
    $$ToDosTableOrderingComposer,
    $$ToDosTableAnnotationComposer,
    $$ToDosTableCreateCompanionBuilder,
    $$ToDosTableUpdateCompanionBuilder,
    (ToDo, $$ToDosTableReferences),
    ToDo,
    PrefetchHooks Function(
        {bool recordingToDosRefs, bool timeblockToDosRefs})> {
  $$ToDosTableTableManager(_$AppDatabase db, $ToDosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ToDosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ToDosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ToDosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> description = const Value.absent(),
            Value<bool> isDone = const Value.absent(),
          }) =>
              ToDosCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            title: title,
            description: description,
            isDone: isDone,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            required String title,
            Value<String> description = const Value.absent(),
            Value<bool> isDone = const Value.absent(),
          }) =>
              ToDosCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            title: title,
            description: description,
            isDone: isDone,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$ToDosTable, ToDo>(table),
                    $$ToDosTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {recordingToDosRefs = false, timeblockToDosRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (recordingToDosRefs) db.recordingToDos,
                if (timeblockToDosRefs) db.timeblockToDos
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (recordingToDosRefs)
                    await $_getPrefetchedData<ToDo, $ToDosTable, RecordingToDo>(
                        currentTable: table,
                        referencedTable:
                            $$ToDosTableReferences._recordingToDosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ToDosTableReferences(db, table, p0)
                                .recordingToDosRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.toDoId == item.id),
                        typedResults: items),
                  if (timeblockToDosRefs)
                    await $_getPrefetchedData<ToDo, $ToDosTable, TimeblockToDo>(
                        currentTable: table,
                        referencedTable:
                            $$ToDosTableReferences._timeblockToDosRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ToDosTableReferences(db, table, p0)
                                .timeblockToDosRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.toDoId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ToDosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $ToDosTable,
    ToDo,
    $$ToDosTableFilterComposer,
    $$ToDosTableOrderingComposer,
    $$ToDosTableAnnotationComposer,
    $$ToDosTableCreateCompanionBuilder,
    $$ToDosTableUpdateCompanionBuilder,
    (ToDo, $$ToDosTableReferences),
    ToDo,
    PrefetchHooks Function({bool recordingToDosRefs, bool timeblockToDosRefs})>;
typedef $$RecordingToDosTableCreateCompanionBuilder = RecordingToDosCompanion
    Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  required int recordingId,
  required int toDoId,
});
typedef $$RecordingToDosTableUpdateCompanionBuilder = RecordingToDosCompanion
    Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int> recordingId,
  Value<int> toDoId,
});

final class $$RecordingToDosTableReferences
    extends BaseReferences<_$AppDatabase, $RecordingToDosTable, RecordingToDo> {
  $$RecordingToDosTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $RecordingsTable _recordingIdTable(_$AppDatabase db) => db.recordings
      .createAlias('recording_to_dos__recording_id__recordings__id');

  $$RecordingsTableProcessedTableManager get recordingId {
    final $_column = $_itemColumn<int>('recording_id')!;

    final manager = $$RecordingsTableTableManager($_db, $_db.recordings)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_recordingIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ToDosTable _toDoIdTable(_$AppDatabase db) =>
      db.toDos.createAlias('recording_to_dos__to_do_id__to_dos__id');

  $$ToDosTableProcessedTableManager get toDoId {
    final $_column = $_itemColumn<int>('to_do_id')!;

    final manager = $$ToDosTableTableManager($_db, $_db.toDos)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_toDoIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$RecordingToDosTableFilterComposer
    extends Composer<_$AppDatabase, $RecordingToDosTable> {
  $$RecordingToDosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  $$RecordingsTableFilterComposer get recordingId {
    final $$RecordingsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.recordingId,
        referencedTable: $db.recordings,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingsTableFilterComposer(
              $db: $db,
              $table: $db.recordings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableFilterComposer get toDoId {
    final $$ToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableFilterComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$RecordingToDosTableOrderingComposer
    extends Composer<_$AppDatabase, $RecordingToDosTable> {
  $$RecordingToDosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  $$RecordingsTableOrderingComposer get recordingId {
    final $$RecordingsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.recordingId,
        referencedTable: $db.recordings,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingsTableOrderingComposer(
              $db: $db,
              $table: $db.recordings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableOrderingComposer get toDoId {
    final $$ToDosTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableOrderingComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$RecordingToDosTableAnnotationComposer
    extends Composer<_$AppDatabase, $RecordingToDosTable> {
  $$RecordingToDosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  $$RecordingsTableAnnotationComposer get recordingId {
    final $$RecordingsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.recordingId,
        referencedTable: $db.recordings,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$RecordingsTableAnnotationComposer(
              $db: $db,
              $table: $db.recordings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableAnnotationComposer get toDoId {
    final $$ToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$RecordingToDosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $RecordingToDosTable,
    RecordingToDo,
    $$RecordingToDosTableFilterComposer,
    $$RecordingToDosTableOrderingComposer,
    $$RecordingToDosTableAnnotationComposer,
    $$RecordingToDosTableCreateCompanionBuilder,
    $$RecordingToDosTableUpdateCompanionBuilder,
    (RecordingToDo, $$RecordingToDosTableReferences),
    RecordingToDo,
    PrefetchHooks Function({bool recordingId, bool toDoId})> {
  $$RecordingToDosTableTableManager(
      _$AppDatabase db, $RecordingToDosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RecordingToDosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RecordingToDosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RecordingToDosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int> recordingId = const Value.absent(),
            Value<int> toDoId = const Value.absent(),
          }) =>
              RecordingToDosCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            recordingId: recordingId,
            toDoId: toDoId,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            required int recordingId,
            required int toDoId,
          }) =>
              RecordingToDosCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            recordingId: recordingId,
            toDoId: toDoId,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$RecordingToDosTable, RecordingToDo>(table),
                    $$RecordingToDosTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({recordingId = false, toDoId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (recordingId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.recordingId,
                    referencedTable:
                        $$RecordingToDosTableReferences._recordingIdTable(db),
                    referencedColumn: $$RecordingToDosTableReferences
                        ._recordingIdTable(db)
                        .id,
                  ) as T;
                }
                if (toDoId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.toDoId,
                    referencedTable:
                        $$RecordingToDosTableReferences._toDoIdTable(db),
                    referencedColumn:
                        $$RecordingToDosTableReferences._toDoIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$RecordingToDosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $RecordingToDosTable,
    RecordingToDo,
    $$RecordingToDosTableFilterComposer,
    $$RecordingToDosTableOrderingComposer,
    $$RecordingToDosTableAnnotationComposer,
    $$RecordingToDosTableCreateCompanionBuilder,
    $$RecordingToDosTableUpdateCompanionBuilder,
    (RecordingToDo, $$RecordingToDosTableReferences),
    RecordingToDo,
    PrefetchHooks Function({bool recordingId, bool toDoId})>;
typedef $$TimeblockToDosTableCreateCompanionBuilder = TimeblockToDosCompanion
    Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  required int timeblockId,
  required int toDoId,
});
typedef $$TimeblockToDosTableUpdateCompanionBuilder = TimeblockToDosCompanion
    Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int> timeblockId,
  Value<int> toDoId,
});

final class $$TimeblockToDosTableReferences
    extends BaseReferences<_$AppDatabase, $TimeblockToDosTable, TimeblockToDo> {
  $$TimeblockToDosTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $TimeblocksTable _timeblockIdTable(_$AppDatabase db) => db.timeblocks
      .createAlias('timeblock_to_dos__timeblock_id__timeblocks__id');

  $$TimeblocksTableProcessedTableManager get timeblockId {
    final $_column = $_itemColumn<int>('timeblock_id')!;

    final manager = $$TimeblocksTableTableManager($_db, $_db.timeblocks)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_timeblockIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ToDosTable _toDoIdTable(_$AppDatabase db) =>
      db.toDos.createAlias('timeblock_to_dos__to_do_id__to_dos__id');

  $$ToDosTableProcessedTableManager get toDoId {
    final $_column = $_itemColumn<int>('to_do_id')!;

    final manager = $$ToDosTableTableManager($_db, $_db.toDos)
        .filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_toDoIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$TimeblockToDosTableFilterComposer
    extends Composer<_$AppDatabase, $TimeblockToDosTable> {
  $$TimeblockToDosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  $$TimeblocksTableFilterComposer get timeblockId {
    final $$TimeblocksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.timeblockId,
        referencedTable: $db.timeblocks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblocksTableFilterComposer(
              $db: $db,
              $table: $db.timeblocks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableFilterComposer get toDoId {
    final $$ToDosTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableFilterComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$TimeblockToDosTableOrderingComposer
    extends Composer<_$AppDatabase, $TimeblockToDosTable> {
  $$TimeblockToDosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnOrderings(column));

  $$TimeblocksTableOrderingComposer get timeblockId {
    final $$TimeblocksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.timeblockId,
        referencedTable: $db.timeblocks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblocksTableOrderingComposer(
              $db: $db,
              $table: $db.timeblocks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableOrderingComposer get toDoId {
    final $$ToDosTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableOrderingComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$TimeblockToDosTableAnnotationComposer
    extends Composer<_$AppDatabase, $TimeblockToDosTable> {
  $$TimeblockToDosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => column);

  GeneratedColumn<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => column);

  $$TimeblocksTableAnnotationComposer get timeblockId {
    final $$TimeblocksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.timeblockId,
        referencedTable: $db.timeblocks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$TimeblocksTableAnnotationComposer(
              $db: $db,
              $table: $db.timeblocks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ToDosTableAnnotationComposer get toDoId {
    final $$ToDosTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.toDoId,
        referencedTable: $db.toDos,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ToDosTableAnnotationComposer(
              $db: $db,
              $table: $db.toDos,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$TimeblockToDosTableTableManager extends RootTableManager<
    _$AppDatabase,
    $TimeblockToDosTable,
    TimeblockToDo,
    $$TimeblockToDosTableFilterComposer,
    $$TimeblockToDosTableOrderingComposer,
    $$TimeblockToDosTableAnnotationComposer,
    $$TimeblockToDosTableCreateCompanionBuilder,
    $$TimeblockToDosTableUpdateCompanionBuilder,
    (TimeblockToDo, $$TimeblockToDosTableReferences),
    TimeblockToDo,
    PrefetchHooks Function({bool timeblockId, bool toDoId})> {
  $$TimeblockToDosTableTableManager(
      _$AppDatabase db, $TimeblockToDosTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TimeblockToDosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TimeblockToDosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TimeblockToDosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int> timeblockId = const Value.absent(),
            Value<int> toDoId = const Value.absent(),
          }) =>
              TimeblockToDosCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            timeblockId: timeblockId,
            toDoId: toDoId,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            required int timeblockId,
            required int toDoId,
          }) =>
              TimeblockToDosCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            timeblockId: timeblockId,
            toDoId: toDoId,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$TimeblockToDosTable, TimeblockToDo>(table),
                    $$TimeblockToDosTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({timeblockId = false, toDoId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (timeblockId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.timeblockId,
                    referencedTable:
                        $$TimeblockToDosTableReferences._timeblockIdTable(db),
                    referencedColumn: $$TimeblockToDosTableReferences
                        ._timeblockIdTable(db)
                        .id,
                  ) as T;
                }
                if (toDoId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.toDoId,
                    referencedTable:
                        $$TimeblockToDosTableReferences._toDoIdTable(db),
                    referencedColumn:
                        $$TimeblockToDosTableReferences._toDoIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$TimeblockToDosTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $TimeblockToDosTable,
    TimeblockToDo,
    $$TimeblockToDosTableFilterComposer,
    $$TimeblockToDosTableOrderingComposer,
    $$TimeblockToDosTableAnnotationComposer,
    $$TimeblockToDosTableCreateCompanionBuilder,
    $$TimeblockToDosTableUpdateCompanionBuilder,
    (TimeblockToDo, $$TimeblockToDosTableReferences),
    TimeblockToDo,
    PrefetchHooks Function({bool timeblockId, bool toDoId})>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db, _db.timeblocks);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db, _db.recordings);
  $$SyncStatesTableTableManager get syncStates =>
      $$SyncStatesTableTableManager(_db, _db.syncStates);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db, _db.deletions);
  $$ToDosTableTableManager get toDos =>
      $$ToDosTableTableManager(_db, _db.toDos);
  $$RecordingToDosTableTableManager get recordingToDos =>
      $$RecordingToDosTableTableManager(_db, _db.recordingToDos);
  $$TimeblockToDosTableTableManager get timeblockToDos =>
      $$TimeblockToDosTableTableManager(_db, _db.timeblockToDos);
}
