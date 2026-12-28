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
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
      'user_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _isTeamMeta = const VerificationMeta('isTeam');
  @override
  late final GeneratedColumn<bool> isTeam = GeneratedColumn<bool>(
      'is_team', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_team" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _needsUploadMeta =
      const VerificationMeta('needsUpload');
  @override
  late final GeneratedColumn<bool> needsUpload = GeneratedColumn<bool>(
      'needs_upload', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("needs_upload" IN (0, 1))'),
      defaultValue: const Constant(true));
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
  static const VerificationMeta _defaultPaymentTypeMeta =
      const VerificationMeta('defaultPaymentType');
  @override
  late final GeneratedColumn<String> defaultPaymentType =
      GeneratedColumn<String>('default_payment_type', aliasedName, false,
          type: DriftSqlType.string,
          requiredDuringInsert: false,
          defaultValue: const Constant(paymentTypeNone));
  static const VerificationMeta _defaultPaymentMeta =
      const VerificationMeta('defaultPayment');
  @override
  late final GeneratedColumn<int> defaultPayment = GeneratedColumn<int>(
      'default_payment', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _autoBreakAfterMeta =
      const VerificationMeta('autoBreakAfter');
  @override
  late final GeneratedColumn<int> autoBreakAfter = GeneratedColumn<int>(
      'auto_break_after', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _autoBreakDurationMeta =
      const VerificationMeta('autoBreakDuration');
  @override
  late final GeneratedColumn<int> autoBreakDuration = GeneratedColumn<int>(
      'auto_break_duration', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        lastChange,
        syncIdHash,
        userId,
        isTeam,
        needsUpload,
        name,
        color,
        defaultPaymentType,
        defaultPayment,
        autoBreakAfter,
        autoBreakDuration
      ];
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
    if (data.containsKey('user_id')) {
      context.handle(_userIdMeta,
          userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta));
    }
    if (data.containsKey('is_team')) {
      context.handle(_isTeamMeta,
          isTeam.isAcceptableOrUnknown(data['is_team']!, _isTeamMeta));
    }
    if (data.containsKey('needs_upload')) {
      context.handle(
          _needsUploadMeta,
          needsUpload.isAcceptableOrUnknown(
              data['needs_upload']!, _needsUploadMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('default_payment_type')) {
      context.handle(
          _defaultPaymentTypeMeta,
          defaultPaymentType.isAcceptableOrUnknown(
              data['default_payment_type']!, _defaultPaymentTypeMeta));
    }
    if (data.containsKey('default_payment')) {
      context.handle(
          _defaultPaymentMeta,
          defaultPayment.isAcceptableOrUnknown(
              data['default_payment']!, _defaultPaymentMeta));
    }
    if (data.containsKey('auto_break_after')) {
      context.handle(
          _autoBreakAfterMeta,
          autoBreakAfter.isAcceptableOrUnknown(
              data['auto_break_after']!, _autoBreakAfterMeta));
    }
    if (data.containsKey('auto_break_duration')) {
      context.handle(
          _autoBreakDurationMeta,
          autoBreakDuration.isAcceptableOrUnknown(
              data['auto_break_duration']!, _autoBreakDurationMeta));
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
      userId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}user_id']),
      isTeam: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_team'])!,
      needsUpload: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}needs_upload'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      color: $ProjectsTable.$convertercolor.fromSql(attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color'])!),
      defaultPaymentType: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}default_payment_type'])!,
      defaultPayment: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}default_payment']),
      autoBreakAfter: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}auto_break_after']),
      autoBreakDuration: attachedDatabase.typeMapping.read(
          DriftSqlType.int, data['${effectivePrefix}auto_break_duration']),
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
  final int? userId;
  final bool isTeam;
  final bool needsUpload;
  final String name;
  final Color color;
  final String defaultPaymentType;
  final int? defaultPayment;
  final int? autoBreakAfter;
  final int? autoBreakDuration;
  const Project(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      this.userId,
      required this.isTeam,
      required this.needsUpload,
      required this.name,
      required this.color,
      required this.defaultPaymentType,
      this.defaultPayment,
      this.autoBreakAfter,
      this.autoBreakDuration});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<int>(userId);
    }
    map['is_team'] = Variable<bool>(isTeam);
    map['needs_upload'] = Variable<bool>(needsUpload);
    map['name'] = Variable<String>(name);
    {
      map['color'] = Variable<int>($ProjectsTable.$convertercolor.toSql(color));
    }
    map['default_payment_type'] = Variable<String>(defaultPaymentType);
    if (!nullToAbsent || defaultPayment != null) {
      map['default_payment'] = Variable<int>(defaultPayment);
    }
    if (!nullToAbsent || autoBreakAfter != null) {
      map['auto_break_after'] = Variable<int>(autoBreakAfter);
    }
    if (!nullToAbsent || autoBreakDuration != null) {
      map['auto_break_duration'] = Variable<int>(autoBreakDuration);
    }
    return map;
  }

  ProjectsCompanion toCompanion(bool nullToAbsent) {
    return ProjectsCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      userId:
          userId == null && nullToAbsent ? const Value.absent() : Value(userId),
      isTeam: Value(isTeam),
      needsUpload: Value(needsUpload),
      name: Value(name),
      color: Value(color),
      defaultPaymentType: Value(defaultPaymentType),
      defaultPayment: defaultPayment == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultPayment),
      autoBreakAfter: autoBreakAfter == null && nullToAbsent
          ? const Value.absent()
          : Value(autoBreakAfter),
      autoBreakDuration: autoBreakDuration == null && nullToAbsent
          ? const Value.absent()
          : Value(autoBreakDuration),
    );
  }

  factory Project.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Project(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      userId: serializer.fromJson<int?>(json['userId']),
      isTeam: serializer.fromJson<bool>(json['isTeam']),
      needsUpload: serializer.fromJson<bool>(json['needsUpload']),
      name: serializer.fromJson<String>(json['name']),
      color: $ProjectsTable.$convertercolor
          .fromJson(serializer.fromJson<int>(json['color'])),
      defaultPaymentType:
          serializer.fromJson<String>(json['defaultPaymentType']),
      defaultPayment: serializer.fromJson<int?>(json['defaultPayment']),
      autoBreakAfter: serializer.fromJson<int?>(json['autoBreakAfter']),
      autoBreakDuration: serializer.fromJson<int?>(json['autoBreakDuration']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'userId': serializer.toJson<int?>(userId),
      'isTeam': serializer.toJson<bool>(isTeam),
      'needsUpload': serializer.toJson<bool>(needsUpload),
      'name': serializer.toJson<String>(name),
      'color':
          serializer.toJson<int>($ProjectsTable.$convertercolor.toJson(color)),
      'defaultPaymentType': serializer.toJson<String>(defaultPaymentType),
      'defaultPayment': serializer.toJson<int?>(defaultPayment),
      'autoBreakAfter': serializer.toJson<int?>(autoBreakAfter),
      'autoBreakDuration': serializer.toJson<int?>(autoBreakDuration),
    };
  }

  Project copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          Value<int?> userId = const Value.absent(),
          bool? isTeam,
          bool? needsUpload,
          String? name,
          Color? color,
          String? defaultPaymentType,
          Value<int?> defaultPayment = const Value.absent(),
          Value<int?> autoBreakAfter = const Value.absent(),
          Value<int?> autoBreakDuration = const Value.absent()}) =>
      Project(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        userId: userId.present ? userId.value : this.userId,
        isTeam: isTeam ?? this.isTeam,
        needsUpload: needsUpload ?? this.needsUpload,
        name: name ?? this.name,
        color: color ?? this.color,
        defaultPaymentType: defaultPaymentType ?? this.defaultPaymentType,
        defaultPayment:
            defaultPayment.present ? defaultPayment.value : this.defaultPayment,
        autoBreakAfter:
            autoBreakAfter.present ? autoBreakAfter.value : this.autoBreakAfter,
        autoBreakDuration: autoBreakDuration.present
            ? autoBreakDuration.value
            : this.autoBreakDuration,
      );
  Project copyWithCompanion(ProjectsCompanion data) {
    return Project(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      userId: data.userId.present ? data.userId.value : this.userId,
      isTeam: data.isTeam.present ? data.isTeam.value : this.isTeam,
      needsUpload:
          data.needsUpload.present ? data.needsUpload.value : this.needsUpload,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      defaultPaymentType: data.defaultPaymentType.present
          ? data.defaultPaymentType.value
          : this.defaultPaymentType,
      defaultPayment: data.defaultPayment.present
          ? data.defaultPayment.value
          : this.defaultPayment,
      autoBreakAfter: data.autoBreakAfter.present
          ? data.autoBreakAfter.value
          : this.autoBreakAfter,
      autoBreakDuration: data.autoBreakDuration.present
          ? data.autoBreakDuration.value
          : this.autoBreakDuration,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Project(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('defaultPaymentType: $defaultPaymentType, ')
          ..write('defaultPayment: $defaultPayment, ')
          ..write('autoBreakAfter: $autoBreakAfter, ')
          ..write('autoBreakDuration: $autoBreakDuration')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      lastChange,
      syncIdHash,
      userId,
      isTeam,
      needsUpload,
      name,
      color,
      defaultPaymentType,
      defaultPayment,
      autoBreakAfter,
      autoBreakDuration);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Project &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.userId == this.userId &&
          other.isTeam == this.isTeam &&
          other.needsUpload == this.needsUpload &&
          other.name == this.name &&
          other.color == this.color &&
          other.defaultPaymentType == this.defaultPaymentType &&
          other.defaultPayment == this.defaultPayment &&
          other.autoBreakAfter == this.autoBreakAfter &&
          other.autoBreakDuration == this.autoBreakDuration);
}

class ProjectsCompanion extends UpdateCompanion<Project> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int?> userId;
  final Value<bool> isTeam;
  final Value<bool> needsUpload;
  final Value<String> name;
  final Value<Color> color;
  final Value<String> defaultPaymentType;
  final Value<int?> defaultPayment;
  final Value<int?> autoBreakAfter;
  final Value<int?> autoBreakDuration;
  const ProjectsCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.defaultPaymentType = const Value.absent(),
    this.defaultPayment = const Value.absent(),
    this.autoBreakAfter = const Value.absent(),
    this.autoBreakDuration = const Value.absent(),
  });
  ProjectsCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    required String name,
    required Color color,
    this.defaultPaymentType = const Value.absent(),
    this.defaultPayment = const Value.absent(),
    this.autoBreakAfter = const Value.absent(),
    this.autoBreakDuration = const Value.absent(),
  })  : name = Value(name),
        color = Value(color);
  static Insertable<Project> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? userId,
    Expression<bool>? isTeam,
    Expression<bool>? needsUpload,
    Expression<String>? name,
    Expression<int>? color,
    Expression<String>? defaultPaymentType,
    Expression<int>? defaultPayment,
    Expression<int>? autoBreakAfter,
    Expression<int>? autoBreakDuration,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (userId != null) 'user_id': userId,
      if (isTeam != null) 'is_team': isTeam,
      if (needsUpload != null) 'needs_upload': needsUpload,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (defaultPaymentType != null)
        'default_payment_type': defaultPaymentType,
      if (defaultPayment != null) 'default_payment': defaultPayment,
      if (autoBreakAfter != null) 'auto_break_after': autoBreakAfter,
      if (autoBreakDuration != null) 'auto_break_duration': autoBreakDuration,
    });
  }

  ProjectsCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int?>? userId,
      Value<bool>? isTeam,
      Value<bool>? needsUpload,
      Value<String>? name,
      Value<Color>? color,
      Value<String>? defaultPaymentType,
      Value<int?>? defaultPayment,
      Value<int?>? autoBreakAfter,
      Value<int?>? autoBreakDuration}) {
    return ProjectsCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      userId: userId ?? this.userId,
      isTeam: isTeam ?? this.isTeam,
      needsUpload: needsUpload ?? this.needsUpload,
      name: name ?? this.name,
      color: color ?? this.color,
      defaultPaymentType: defaultPaymentType ?? this.defaultPaymentType,
      defaultPayment: defaultPayment ?? this.defaultPayment,
      autoBreakAfter: autoBreakAfter ?? this.autoBreakAfter,
      autoBreakDuration: autoBreakDuration ?? this.autoBreakDuration,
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
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (isTeam.present) {
      map['is_team'] = Variable<bool>(isTeam.value);
    }
    if (needsUpload.present) {
      map['needs_upload'] = Variable<bool>(needsUpload.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] =
          Variable<int>($ProjectsTable.$convertercolor.toSql(color.value));
    }
    if (defaultPaymentType.present) {
      map['default_payment_type'] = Variable<String>(defaultPaymentType.value);
    }
    if (defaultPayment.present) {
      map['default_payment'] = Variable<int>(defaultPayment.value);
    }
    if (autoBreakAfter.present) {
      map['auto_break_after'] = Variable<int>(autoBreakAfter.value);
    }
    if (autoBreakDuration.present) {
      map['auto_break_duration'] = Variable<int>(autoBreakDuration.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProjectsCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('defaultPaymentType: $defaultPaymentType, ')
          ..write('defaultPayment: $defaultPayment, ')
          ..write('autoBreakAfter: $autoBreakAfter, ')
          ..write('autoBreakDuration: $autoBreakDuration')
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
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
      'user_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _isTeamMeta = const VerificationMeta('isTeam');
  @override
  late final GeneratedColumn<bool> isTeam = GeneratedColumn<bool>(
      'is_team', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_team" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _needsUploadMeta =
      const VerificationMeta('needsUpload');
  @override
  late final GeneratedColumn<bool> needsUpload = GeneratedColumn<bool>(
      'needs_upload', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("needs_upload" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, true,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, String> date =
      GeneratedColumn<String>('date', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<DateTime>($TimeblocksTable.$converterdate);
  @override
  late final GeneratedColumnWithTypeConverter<TimeOfDay, String> startTime =
      GeneratedColumn<String>('start_time', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<TimeOfDay>($TimeblocksTable.$converterstartTime);
  @override
  late final GeneratedColumnWithTypeConverter<TimeOfDay, String> endTime =
      GeneratedColumn<String>('end_time', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<TimeOfDay>($TimeblocksTable.$converterendTime);
  static const VerificationMeta _recurrenceMeta =
      const VerificationMeta('recurrence');
  @override
  late final GeneratedColumn<String> recurrence = GeneratedColumn<String>(
      'recurrence', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _weekdaysMeta =
      const VerificationMeta('weekdays');
  @override
  late final GeneratedColumn<String> weekdays = GeneratedColumn<String>(
      'weekdays', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, String> endRecurrence =
      GeneratedColumn<String>('end_recurrence', aliasedName, true,
              type: DriftSqlType.string, requiredDuringInsert: false)
          .withConverter<DateTime?>($TimeblocksTable.$converterendRecurrencen);
  static const VerificationMeta _projectHashIdMeta =
      const VerificationMeta('projectHashId');
  @override
  late final GeneratedColumn<String> projectHashId = GeneratedColumn<String>(
      'project_hash_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _overrideForMeta =
      const VerificationMeta('overrideFor');
  @override
  late final GeneratedColumn<String> overrideFor = GeneratedColumn<String>(
      'override_for', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<List<DateTime>, String>
      exceptionDates = GeneratedColumn<String>(
              'exception_dates', aliasedName, false,
              type: DriftSqlType.string,
              requiredDuringInsert: false,
              defaultValue: const Constant('[]'))
          .withConverter<List<DateTime>>(
              $TimeblocksTable.$converterexceptionDates);
  static const VerificationMeta _hasFloatingNotificationMeta =
      const VerificationMeta('hasFloatingNotification');
  @override
  late final GeneratedColumn<bool> hasFloatingNotification =
      GeneratedColumn<bool>('has_floating_notification', aliasedName, false,
          type: DriftSqlType.bool,
          requiredDuringInsert: false,
          defaultConstraints: GeneratedColumn.constraintIsAlways(
              'CHECK ("has_floating_notification" IN (0, 1))'),
          defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [
        id,
        lastChange,
        syncIdHash,
        userId,
        isTeam,
        needsUpload,
        description,
        date,
        startTime,
        endTime,
        recurrence,
        weekdays,
        endRecurrence,
        projectHashId,
        overrideFor,
        exceptionDates,
        hasFloatingNotification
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
    if (data.containsKey('user_id')) {
      context.handle(_userIdMeta,
          userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta));
    }
    if (data.containsKey('is_team')) {
      context.handle(_isTeamMeta,
          isTeam.isAcceptableOrUnknown(data['is_team']!, _isTeamMeta));
    }
    if (data.containsKey('needs_upload')) {
      context.handle(
          _needsUploadMeta,
          needsUpload.isAcceptableOrUnknown(
              data['needs_upload']!, _needsUploadMeta));
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('recurrence')) {
      context.handle(
          _recurrenceMeta,
          recurrence.isAcceptableOrUnknown(
              data['recurrence']!, _recurrenceMeta));
    } else if (isInserting) {
      context.missing(_recurrenceMeta);
    }
    if (data.containsKey('weekdays')) {
      context.handle(_weekdaysMeta,
          weekdays.isAcceptableOrUnknown(data['weekdays']!, _weekdaysMeta));
    }
    if (data.containsKey('project_hash_id')) {
      context.handle(
          _projectHashIdMeta,
          projectHashId.isAcceptableOrUnknown(
              data['project_hash_id']!, _projectHashIdMeta));
    } else if (isInserting) {
      context.missing(_projectHashIdMeta);
    }
    if (data.containsKey('override_for')) {
      context.handle(
          _overrideForMeta,
          overrideFor.isAcceptableOrUnknown(
              data['override_for']!, _overrideForMeta));
    }
    if (data.containsKey('has_floating_notification')) {
      context.handle(
          _hasFloatingNotificationMeta,
          hasFloatingNotification.isAcceptableOrUnknown(
              data['has_floating_notification']!,
              _hasFloatingNotificationMeta));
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
      userId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}user_id']),
      isTeam: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_team'])!,
      needsUpload: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}needs_upload'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description']),
      date: $TimeblocksTable.$converterdate.fromSql(attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}date'])!),
      startTime: $TimeblocksTable.$converterstartTime.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}start_time'])!),
      endTime: $TimeblocksTable.$converterendTime.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}end_time'])!),
      recurrence: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}recurrence'])!,
      weekdays: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}weekdays']),
      endRecurrence: $TimeblocksTable.$converterendRecurrencen.fromSql(
          attachedDatabase.typeMapping.read(
              DriftSqlType.string, data['${effectivePrefix}end_recurrence'])),
      projectHashId: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}project_hash_id'])!,
      overrideFor: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}override_for']),
      exceptionDates: $TimeblocksTable.$converterexceptionDates.fromSql(
          attachedDatabase.typeMapping.read(
              DriftSqlType.string, data['${effectivePrefix}exception_dates'])!),
      hasFloatingNotification: attachedDatabase.typeMapping.read(
          DriftSqlType.bool,
          data['${effectivePrefix}has_floating_notification'])!,
    );
  }

  @override
  $TimeblocksTable createAlias(String alias) {
    return $TimeblocksTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DateTime, String, String> $converterdate =
      const DateConverter();
  static JsonTypeConverter2<TimeOfDay, String, String> $converterstartTime =
      const TimeOfDayConverter();
  static JsonTypeConverter2<TimeOfDay, String, String> $converterendTime =
      const TimeOfDayConverter();
  static JsonTypeConverter2<DateTime, String, String> $converterendRecurrence =
      const DateConverter();
  static JsonTypeConverter2<DateTime?, String?, String?>
      $converterendRecurrencen =
      JsonTypeConverter2.asNullable($converterendRecurrence);
  static JsonTypeConverter2<List<DateTime>, String, List<dynamic>>
      $converterexceptionDates = const DateListConverter();
}

class Timeblock extends DataClass implements Insertable<Timeblock> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int? userId;
  final bool isTeam;
  final bool needsUpload;
  final String? description;
  final DateTime date;
  final TimeOfDay startTime;
  final TimeOfDay endTime;
  final String recurrence;
  final String? weekdays;
  final DateTime? endRecurrence;
  final String projectHashId;
  final String? overrideFor;
  final List<DateTime> exceptionDates;
  final bool hasFloatingNotification;
  const Timeblock(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      this.userId,
      required this.isTeam,
      required this.needsUpload,
      this.description,
      required this.date,
      required this.startTime,
      required this.endTime,
      required this.recurrence,
      this.weekdays,
      this.endRecurrence,
      required this.projectHashId,
      this.overrideFor,
      required this.exceptionDates,
      required this.hasFloatingNotification});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<int>(userId);
    }
    map['is_team'] = Variable<bool>(isTeam);
    map['needs_upload'] = Variable<bool>(needsUpload);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    {
      map['date'] =
          Variable<String>($TimeblocksTable.$converterdate.toSql(date));
    }
    {
      map['start_time'] = Variable<String>(
          $TimeblocksTable.$converterstartTime.toSql(startTime));
    }
    {
      map['end_time'] =
          Variable<String>($TimeblocksTable.$converterendTime.toSql(endTime));
    }
    map['recurrence'] = Variable<String>(recurrence);
    if (!nullToAbsent || weekdays != null) {
      map['weekdays'] = Variable<String>(weekdays);
    }
    if (!nullToAbsent || endRecurrence != null) {
      map['end_recurrence'] = Variable<String>(
          $TimeblocksTable.$converterendRecurrencen.toSql(endRecurrence));
    }
    map['project_hash_id'] = Variable<String>(projectHashId);
    if (!nullToAbsent || overrideFor != null) {
      map['override_for'] = Variable<String>(overrideFor);
    }
    {
      map['exception_dates'] = Variable<String>(
          $TimeblocksTable.$converterexceptionDates.toSql(exceptionDates));
    }
    map['has_floating_notification'] = Variable<bool>(hasFloatingNotification);
    return map;
  }

  TimeblocksCompanion toCompanion(bool nullToAbsent) {
    return TimeblocksCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      userId:
          userId == null && nullToAbsent ? const Value.absent() : Value(userId),
      isTeam: Value(isTeam),
      needsUpload: Value(needsUpload),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      date: Value(date),
      startTime: Value(startTime),
      endTime: Value(endTime),
      recurrence: Value(recurrence),
      weekdays: weekdays == null && nullToAbsent
          ? const Value.absent()
          : Value(weekdays),
      endRecurrence: endRecurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(endRecurrence),
      projectHashId: Value(projectHashId),
      overrideFor: overrideFor == null && nullToAbsent
          ? const Value.absent()
          : Value(overrideFor),
      exceptionDates: Value(exceptionDates),
      hasFloatingNotification: Value(hasFloatingNotification),
    );
  }

  factory Timeblock.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Timeblock(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      userId: serializer.fromJson<int?>(json['userId']),
      isTeam: serializer.fromJson<bool>(json['isTeam']),
      needsUpload: serializer.fromJson<bool>(json['needsUpload']),
      description: serializer.fromJson<String?>(json['description']),
      date: $TimeblocksTable.$converterdate
          .fromJson(serializer.fromJson<String>(json['date'])),
      startTime: $TimeblocksTable.$converterstartTime
          .fromJson(serializer.fromJson<String>(json['startTime'])),
      endTime: $TimeblocksTable.$converterendTime
          .fromJson(serializer.fromJson<String>(json['endTime'])),
      recurrence: serializer.fromJson<String>(json['recurrence']),
      weekdays: serializer.fromJson<String?>(json['weekdays']),
      endRecurrence: $TimeblocksTable.$converterendRecurrencen
          .fromJson(serializer.fromJson<String?>(json['endRecurrence'])),
      projectHashId: serializer.fromJson<String>(json['projectId']),
      overrideFor: serializer.fromJson<String?>(json['overrideFor']),
      exceptionDates: $TimeblocksTable.$converterexceptionDates
          .fromJson(serializer.fromJson<List<dynamic>>(json['exceptionDates'])),
      hasFloatingNotification:
          serializer.fromJson<bool>(json['hasFloatingNotification']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'userId': serializer.toJson<int?>(userId),
      'isTeam': serializer.toJson<bool>(isTeam),
      'needsUpload': serializer.toJson<bool>(needsUpload),
      'description': serializer.toJson<String?>(description),
      'date': serializer
          .toJson<String>($TimeblocksTable.$converterdate.toJson(date)),
      'startTime': serializer.toJson<String>(
          $TimeblocksTable.$converterstartTime.toJson(startTime)),
      'endTime': serializer
          .toJson<String>($TimeblocksTable.$converterendTime.toJson(endTime)),
      'recurrence': serializer.toJson<String>(recurrence),
      'weekdays': serializer.toJson<String?>(weekdays),
      'endRecurrence': serializer.toJson<String?>(
          $TimeblocksTable.$converterendRecurrencen.toJson(endRecurrence)),
      'projectId': serializer.toJson<String>(projectHashId),
      'overrideFor': serializer.toJson<String?>(overrideFor),
      'exceptionDates': serializer.toJson<List<dynamic>>(
          $TimeblocksTable.$converterexceptionDates.toJson(exceptionDates)),
      'hasFloatingNotification':
          serializer.toJson<bool>(hasFloatingNotification),
    };
  }

  Timeblock copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          Value<int?> userId = const Value.absent(),
          bool? isTeam,
          bool? needsUpload,
          Value<String?> description = const Value.absent(),
          DateTime? date,
          TimeOfDay? startTime,
          TimeOfDay? endTime,
          String? recurrence,
          Value<String?> weekdays = const Value.absent(),
          Value<DateTime?> endRecurrence = const Value.absent(),
          String? projectHashId,
          Value<String?> overrideFor = const Value.absent(),
          List<DateTime>? exceptionDates,
          bool? hasFloatingNotification}) =>
      Timeblock(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        userId: userId.present ? userId.value : this.userId,
        isTeam: isTeam ?? this.isTeam,
        needsUpload: needsUpload ?? this.needsUpload,
        description: description.present ? description.value : this.description,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        recurrence: recurrence ?? this.recurrence,
        weekdays: weekdays.present ? weekdays.value : this.weekdays,
        endRecurrence:
            endRecurrence.present ? endRecurrence.value : this.endRecurrence,
        projectHashId: projectHashId ?? this.projectHashId,
        overrideFor: overrideFor.present ? overrideFor.value : this.overrideFor,
        exceptionDates: exceptionDates ?? this.exceptionDates,
        hasFloatingNotification:
            hasFloatingNotification ?? this.hasFloatingNotification,
      );
  Timeblock copyWithCompanion(TimeblocksCompanion data) {
    return Timeblock(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      userId: data.userId.present ? data.userId.value : this.userId,
      isTeam: data.isTeam.present ? data.isTeam.value : this.isTeam,
      needsUpload:
          data.needsUpload.present ? data.needsUpload.value : this.needsUpload,
      description:
          data.description.present ? data.description.value : this.description,
      date: data.date.present ? data.date.value : this.date,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      recurrence:
          data.recurrence.present ? data.recurrence.value : this.recurrence,
      weekdays: data.weekdays.present ? data.weekdays.value : this.weekdays,
      endRecurrence: data.endRecurrence.present
          ? data.endRecurrence.value
          : this.endRecurrence,
      projectHashId: data.projectHashId.present
          ? data.projectHashId.value
          : this.projectHashId,
      overrideFor:
          data.overrideFor.present ? data.overrideFor.value : this.overrideFor,
      exceptionDates: data.exceptionDates.present
          ? data.exceptionDates.value
          : this.exceptionDates,
      hasFloatingNotification: data.hasFloatingNotification.present
          ? data.hasFloatingNotification.value
          : this.hasFloatingNotification,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Timeblock(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('description: $description, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('weekdays: $weekdays, ')
          ..write('endRecurrence: $endRecurrence, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('overrideFor: $overrideFor, ')
          ..write('exceptionDates: $exceptionDates, ')
          ..write('hasFloatingNotification: $hasFloatingNotification')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      lastChange,
      syncIdHash,
      userId,
      isTeam,
      needsUpload,
      description,
      date,
      startTime,
      endTime,
      recurrence,
      weekdays,
      endRecurrence,
      projectHashId,
      overrideFor,
      exceptionDates,
      hasFloatingNotification);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Timeblock &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.userId == this.userId &&
          other.isTeam == this.isTeam &&
          other.needsUpload == this.needsUpload &&
          other.description == this.description &&
          other.date == this.date &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.recurrence == this.recurrence &&
          other.weekdays == this.weekdays &&
          other.endRecurrence == this.endRecurrence &&
          other.projectHashId == this.projectHashId &&
          other.overrideFor == this.overrideFor &&
          other.exceptionDates == this.exceptionDates &&
          other.hasFloatingNotification == this.hasFloatingNotification);
}

class TimeblocksCompanion extends UpdateCompanion<Timeblock> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int?> userId;
  final Value<bool> isTeam;
  final Value<bool> needsUpload;
  final Value<String?> description;
  final Value<DateTime> date;
  final Value<TimeOfDay> startTime;
  final Value<TimeOfDay> endTime;
  final Value<String> recurrence;
  final Value<String?> weekdays;
  final Value<DateTime?> endRecurrence;
  final Value<String> projectHashId;
  final Value<String?> overrideFor;
  final Value<List<DateTime>> exceptionDates;
  final Value<bool> hasFloatingNotification;
  const TimeblocksCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    this.description = const Value.absent(),
    this.date = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.recurrence = const Value.absent(),
    this.weekdays = const Value.absent(),
    this.endRecurrence = const Value.absent(),
    this.projectHashId = const Value.absent(),
    this.overrideFor = const Value.absent(),
    this.exceptionDates = const Value.absent(),
    this.hasFloatingNotification = const Value.absent(),
  });
  TimeblocksCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    this.description = const Value.absent(),
    required DateTime date,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required String recurrence,
    this.weekdays = const Value.absent(),
    this.endRecurrence = const Value.absent(),
    required String projectHashId,
    this.overrideFor = const Value.absent(),
    this.exceptionDates = const Value.absent(),
    this.hasFloatingNotification = const Value.absent(),
  })  : date = Value(date),
        startTime = Value(startTime),
        endTime = Value(endTime),
        recurrence = Value(recurrence),
        projectHashId = Value(projectHashId);
  static Insertable<Timeblock> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? userId,
    Expression<bool>? isTeam,
    Expression<bool>? needsUpload,
    Expression<String>? description,
    Expression<String>? date,
    Expression<String>? startTime,
    Expression<String>? endTime,
    Expression<String>? recurrence,
    Expression<String>? weekdays,
    Expression<String>? endRecurrence,
    Expression<String>? projectHashId,
    Expression<String>? overrideFor,
    Expression<String>? exceptionDates,
    Expression<bool>? hasFloatingNotification,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (userId != null) 'user_id': userId,
      if (isTeam != null) 'is_team': isTeam,
      if (needsUpload != null) 'needs_upload': needsUpload,
      if (description != null) 'description': description,
      if (date != null) 'date': date,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (recurrence != null) 'recurrence': recurrence,
      if (weekdays != null) 'weekdays': weekdays,
      if (endRecurrence != null) 'end_recurrence': endRecurrence,
      if (projectHashId != null) 'project_hash_id': projectHashId,
      if (overrideFor != null) 'override_for': overrideFor,
      if (exceptionDates != null) 'exception_dates': exceptionDates,
      if (hasFloatingNotification != null)
        'has_floating_notification': hasFloatingNotification,
    });
  }

  TimeblocksCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int?>? userId,
      Value<bool>? isTeam,
      Value<bool>? needsUpload,
      Value<String?>? description,
      Value<DateTime>? date,
      Value<TimeOfDay>? startTime,
      Value<TimeOfDay>? endTime,
      Value<String>? recurrence,
      Value<String?>? weekdays,
      Value<DateTime?>? endRecurrence,
      Value<String>? projectHashId,
      Value<String?>? overrideFor,
      Value<List<DateTime>>? exceptionDates,
      Value<bool>? hasFloatingNotification}) {
    return TimeblocksCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      userId: userId ?? this.userId,
      isTeam: isTeam ?? this.isTeam,
      needsUpload: needsUpload ?? this.needsUpload,
      description: description ?? this.description,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      recurrence: recurrence ?? this.recurrence,
      weekdays: weekdays ?? this.weekdays,
      endRecurrence: endRecurrence ?? this.endRecurrence,
      projectHashId: projectHashId ?? this.projectHashId,
      overrideFor: overrideFor ?? this.overrideFor,
      exceptionDates: exceptionDates ?? this.exceptionDates,
      hasFloatingNotification:
          hasFloatingNotification ?? this.hasFloatingNotification,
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
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (isTeam.present) {
      map['is_team'] = Variable<bool>(isTeam.value);
    }
    if (needsUpload.present) {
      map['needs_upload'] = Variable<bool>(needsUpload.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (date.present) {
      map['date'] =
          Variable<String>($TimeblocksTable.$converterdate.toSql(date.value));
    }
    if (startTime.present) {
      map['start_time'] = Variable<String>(
          $TimeblocksTable.$converterstartTime.toSql(startTime.value));
    }
    if (endTime.present) {
      map['end_time'] = Variable<String>(
          $TimeblocksTable.$converterendTime.toSql(endTime.value));
    }
    if (recurrence.present) {
      map['recurrence'] = Variable<String>(recurrence.value);
    }
    if (weekdays.present) {
      map['weekdays'] = Variable<String>(weekdays.value);
    }
    if (endRecurrence.present) {
      map['end_recurrence'] = Variable<String>(
          $TimeblocksTable.$converterendRecurrencen.toSql(endRecurrence.value));
    }
    if (projectHashId.present) {
      map['project_hash_id'] = Variable<String>(projectHashId.value);
    }
    if (overrideFor.present) {
      map['override_for'] = Variable<String>(overrideFor.value);
    }
    if (exceptionDates.present) {
      map['exception_dates'] = Variable<String>($TimeblocksTable
          .$converterexceptionDates
          .toSql(exceptionDates.value));
    }
    if (hasFloatingNotification.present) {
      map['has_floating_notification'] =
          Variable<bool>(hasFloatingNotification.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimeblocksCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('description: $description, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('recurrence: $recurrence, ')
          ..write('weekdays: $weekdays, ')
          ..write('endRecurrence: $endRecurrence, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('overrideFor: $overrideFor, ')
          ..write('exceptionDates: $exceptionDates, ')
          ..write('hasFloatingNotification: $hasFloatingNotification')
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
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
      'user_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _isTeamMeta = const VerificationMeta('isTeam');
  @override
  late final GeneratedColumn<bool> isTeam = GeneratedColumn<bool>(
      'is_team', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_team" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _needsUploadMeta =
      const VerificationMeta('needsUpload');
  @override
  late final GeneratedColumn<bool> needsUpload = GeneratedColumn<bool>(
      'needs_upload', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("needs_upload" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _projectHashIdMeta =
      const VerificationMeta('projectHashId');
  @override
  late final GeneratedColumn<String> projectHashId = GeneratedColumn<String>(
      'project_hash_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime, String> date =
      GeneratedColumn<String>('date', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<DateTime>($RecordingsTable.$converterdate);
  @override
  late final GeneratedColumnWithTypeConverter<WallTime, String> startTime =
      GeneratedColumn<String>('start_time', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<WallTime>($RecordingsTable.$converterstartTime);
  @override
  late final GeneratedColumnWithTypeConverter<WallTime?, String> endTime =
      GeneratedColumn<String>('end_time', aliasedName, true,
              type: DriftSqlType.string, requiredDuringInsert: false)
          .withConverter<WallTime?>($RecordingsTable.$converterendTimen);
  static const VerificationMeta _paymentTypeMeta =
      const VerificationMeta('paymentType');
  @override
  late final GeneratedColumn<String> paymentType = GeneratedColumn<String>(
      'payment_type', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(paymentTypeNone));
  static const VerificationMeta _paymentMeta =
      const VerificationMeta('payment');
  @override
  late final GeneratedColumn<int> payment = GeneratedColumn<int>(
      'payment', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  late final GeneratedColumnWithTypeConverter<List<RecordingBreak>, String>
      breaks = GeneratedColumn<String>('breaks', aliasedName, false,
              type: DriftSqlType.string,
              requiredDuringInsert: false,
              defaultValue: const Constant('[]'))
          .withConverter<List<RecordingBreak>>(
              $RecordingsTable.$converterbreaks);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        lastChange,
        syncIdHash,
        userId,
        isTeam,
        needsUpload,
        projectHashId,
        description,
        date,
        startTime,
        endTime,
        paymentType,
        payment,
        breaks
      ];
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
    if (data.containsKey('user_id')) {
      context.handle(_userIdMeta,
          userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta));
    }
    if (data.containsKey('is_team')) {
      context.handle(_isTeamMeta,
          isTeam.isAcceptableOrUnknown(data['is_team']!, _isTeamMeta));
    }
    if (data.containsKey('needs_upload')) {
      context.handle(
          _needsUploadMeta,
          needsUpload.isAcceptableOrUnknown(
              data['needs_upload']!, _needsUploadMeta));
    }
    if (data.containsKey('project_hash_id')) {
      context.handle(
          _projectHashIdMeta,
          projectHashId.isAcceptableOrUnknown(
              data['project_hash_id']!, _projectHashIdMeta));
    } else if (isInserting) {
      context.missing(_projectHashIdMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('payment_type')) {
      context.handle(
          _paymentTypeMeta,
          paymentType.isAcceptableOrUnknown(
              data['payment_type']!, _paymentTypeMeta));
    }
    if (data.containsKey('payment')) {
      context.handle(_paymentMeta,
          payment.isAcceptableOrUnknown(data['payment']!, _paymentMeta));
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
      userId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}user_id']),
      isTeam: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_team'])!,
      needsUpload: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}needs_upload'])!,
      projectHashId: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}project_hash_id'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description']),
      date: $RecordingsTable.$converterdate.fromSql(attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}date'])!),
      startTime: $RecordingsTable.$converterstartTime.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}start_time'])!),
      endTime: $RecordingsTable.$converterendTimen.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}end_time'])),
      paymentType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}payment_type'])!,
      payment: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}payment']),
      breaks: $RecordingsTable.$converterbreaks.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}breaks'])!),
    );
  }

  @override
  $RecordingsTable createAlias(String alias) {
    return $RecordingsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DateTime, String, String> $converterdate =
      const DateConverter();
  static JsonTypeConverter2<WallTime, String, String> $converterstartTime =
      const WallTimeConverter();
  static JsonTypeConverter2<WallTime, String, String> $converterendTime =
      const WallTimeConverter();
  static JsonTypeConverter2<WallTime?, String?, String?> $converterendTimen =
      JsonTypeConverter2.asNullable($converterendTime);
  static JsonTypeConverter2<List<RecordingBreak>, String, List<dynamic>>
      $converterbreaks = const BreakListConverter();
}

class Recording extends DataClass implements Insertable<Recording> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int? userId;
  final bool isTeam;
  final bool needsUpload;
  final String projectHashId;
  final String? description;
  final DateTime date;
  final WallTime startTime;
  final WallTime? endTime;
  final String paymentType;
  final int? payment;
  final List<RecordingBreak> breaks;
  const Recording(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      this.userId,
      required this.isTeam,
      required this.needsUpload,
      required this.projectHashId,
      this.description,
      required this.date,
      required this.startTime,
      this.endTime,
      required this.paymentType,
      this.payment,
      required this.breaks});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<int>(userId);
    }
    map['is_team'] = Variable<bool>(isTeam);
    map['needs_upload'] = Variable<bool>(needsUpload);
    map['project_hash_id'] = Variable<String>(projectHashId);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    {
      map['date'] =
          Variable<String>($RecordingsTable.$converterdate.toSql(date));
    }
    {
      map['start_time'] = Variable<String>(
          $RecordingsTable.$converterstartTime.toSql(startTime));
    }
    if (!nullToAbsent || endTime != null) {
      map['end_time'] =
          Variable<String>($RecordingsTable.$converterendTimen.toSql(endTime));
    }
    map['payment_type'] = Variable<String>(paymentType);
    if (!nullToAbsent || payment != null) {
      map['payment'] = Variable<int>(payment);
    }
    {
      map['breaks'] =
          Variable<String>($RecordingsTable.$converterbreaks.toSql(breaks));
    }
    return map;
  }

  RecordingsCompanion toCompanion(bool nullToAbsent) {
    return RecordingsCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      userId:
          userId == null && nullToAbsent ? const Value.absent() : Value(userId),
      isTeam: Value(isTeam),
      needsUpload: Value(needsUpload),
      projectHashId: Value(projectHashId),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      date: Value(date),
      startTime: Value(startTime),
      endTime: endTime == null && nullToAbsent
          ? const Value.absent()
          : Value(endTime),
      paymentType: Value(paymentType),
      payment: payment == null && nullToAbsent
          ? const Value.absent()
          : Value(payment),
      breaks: Value(breaks),
    );
  }

  factory Recording.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Recording(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      userId: serializer.fromJson<int?>(json['userId']),
      isTeam: serializer.fromJson<bool>(json['isTeam']),
      needsUpload: serializer.fromJson<bool>(json['needsUpload']),
      projectHashId: serializer.fromJson<String>(json['projectId']),
      description: serializer.fromJson<String?>(json['description']),
      date: $RecordingsTable.$converterdate
          .fromJson(serializer.fromJson<String>(json['date'])),
      startTime: $RecordingsTable.$converterstartTime
          .fromJson(serializer.fromJson<String>(json['startTime'])),
      endTime: $RecordingsTable.$converterendTimen
          .fromJson(serializer.fromJson<String?>(json['endTime'])),
      paymentType: serializer.fromJson<String>(json['paymentType']),
      payment: serializer.fromJson<int?>(json['payment']),
      breaks: $RecordingsTable.$converterbreaks
          .fromJson(serializer.fromJson<List<dynamic>>(json['breaks'])),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'userId': serializer.toJson<int?>(userId),
      'isTeam': serializer.toJson<bool>(isTeam),
      'needsUpload': serializer.toJson<bool>(needsUpload),
      'projectId': serializer.toJson<String>(projectHashId),
      'description': serializer.toJson<String?>(description),
      'date': serializer
          .toJson<String>($RecordingsTable.$converterdate.toJson(date)),
      'startTime': serializer.toJson<String>(
          $RecordingsTable.$converterstartTime.toJson(startTime)),
      'endTime': serializer
          .toJson<String?>($RecordingsTable.$converterendTimen.toJson(endTime)),
      'paymentType': serializer.toJson<String>(paymentType),
      'payment': serializer.toJson<int?>(payment),
      'breaks': serializer.toJson<List<dynamic>>(
          $RecordingsTable.$converterbreaks.toJson(breaks)),
    };
  }

  Recording copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          Value<int?> userId = const Value.absent(),
          bool? isTeam,
          bool? needsUpload,
          String? projectHashId,
          Value<String?> description = const Value.absent(),
          DateTime? date,
          WallTime? startTime,
          Value<WallTime?> endTime = const Value.absent(),
          String? paymentType,
          Value<int?> payment = const Value.absent(),
          List<RecordingBreak>? breaks}) =>
      Recording(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        userId: userId.present ? userId.value : this.userId,
        isTeam: isTeam ?? this.isTeam,
        needsUpload: needsUpload ?? this.needsUpload,
        projectHashId: projectHashId ?? this.projectHashId,
        description: description.present ? description.value : this.description,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime.present ? endTime.value : this.endTime,
        paymentType: paymentType ?? this.paymentType,
        payment: payment.present ? payment.value : this.payment,
        breaks: breaks ?? this.breaks,
      );
  Recording copyWithCompanion(RecordingsCompanion data) {
    return Recording(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      userId: data.userId.present ? data.userId.value : this.userId,
      isTeam: data.isTeam.present ? data.isTeam.value : this.isTeam,
      needsUpload:
          data.needsUpload.present ? data.needsUpload.value : this.needsUpload,
      projectHashId: data.projectHashId.present
          ? data.projectHashId.value
          : this.projectHashId,
      description:
          data.description.present ? data.description.value : this.description,
      date: data.date.present ? data.date.value : this.date,
      startTime: data.startTime.present ? data.startTime.value : this.startTime,
      endTime: data.endTime.present ? data.endTime.value : this.endTime,
      paymentType:
          data.paymentType.present ? data.paymentType.value : this.paymentType,
      payment: data.payment.present ? data.payment.value : this.payment,
      breaks: data.breaks.present ? data.breaks.value : this.breaks,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Recording(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('description: $description, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('paymentType: $paymentType, ')
          ..write('payment: $payment, ')
          ..write('breaks: $breaks')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      lastChange,
      syncIdHash,
      userId,
      isTeam,
      needsUpload,
      projectHashId,
      description,
      date,
      startTime,
      endTime,
      paymentType,
      payment,
      breaks);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Recording &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.userId == this.userId &&
          other.isTeam == this.isTeam &&
          other.needsUpload == this.needsUpload &&
          other.projectHashId == this.projectHashId &&
          other.description == this.description &&
          other.date == this.date &&
          other.startTime == this.startTime &&
          other.endTime == this.endTime &&
          other.paymentType == this.paymentType &&
          other.payment == this.payment &&
          other.breaks == this.breaks);
}

class RecordingsCompanion extends UpdateCompanion<Recording> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int?> userId;
  final Value<bool> isTeam;
  final Value<bool> needsUpload;
  final Value<String> projectHashId;
  final Value<String?> description;
  final Value<DateTime> date;
  final Value<WallTime> startTime;
  final Value<WallTime?> endTime;
  final Value<String> paymentType;
  final Value<int?> payment;
  final Value<List<RecordingBreak>> breaks;
  const RecordingsCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    this.projectHashId = const Value.absent(),
    this.description = const Value.absent(),
    this.date = const Value.absent(),
    this.startTime = const Value.absent(),
    this.endTime = const Value.absent(),
    this.paymentType = const Value.absent(),
    this.payment = const Value.absent(),
    this.breaks = const Value.absent(),
  });
  RecordingsCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    required String projectHashId,
    this.description = const Value.absent(),
    required DateTime date,
    required WallTime startTime,
    this.endTime = const Value.absent(),
    this.paymentType = const Value.absent(),
    this.payment = const Value.absent(),
    this.breaks = const Value.absent(),
  })  : projectHashId = Value(projectHashId),
        date = Value(date),
        startTime = Value(startTime);
  static Insertable<Recording> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? userId,
    Expression<bool>? isTeam,
    Expression<bool>? needsUpload,
    Expression<String>? projectHashId,
    Expression<String>? description,
    Expression<String>? date,
    Expression<String>? startTime,
    Expression<String>? endTime,
    Expression<String>? paymentType,
    Expression<int>? payment,
    Expression<String>? breaks,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (userId != null) 'user_id': userId,
      if (isTeam != null) 'is_team': isTeam,
      if (needsUpload != null) 'needs_upload': needsUpload,
      if (projectHashId != null) 'project_hash_id': projectHashId,
      if (description != null) 'description': description,
      if (date != null) 'date': date,
      if (startTime != null) 'start_time': startTime,
      if (endTime != null) 'end_time': endTime,
      if (paymentType != null) 'payment_type': paymentType,
      if (payment != null) 'payment': payment,
      if (breaks != null) 'breaks': breaks,
    });
  }

  RecordingsCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int?>? userId,
      Value<bool>? isTeam,
      Value<bool>? needsUpload,
      Value<String>? projectHashId,
      Value<String?>? description,
      Value<DateTime>? date,
      Value<WallTime>? startTime,
      Value<WallTime?>? endTime,
      Value<String>? paymentType,
      Value<int?>? payment,
      Value<List<RecordingBreak>>? breaks}) {
    return RecordingsCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      userId: userId ?? this.userId,
      isTeam: isTeam ?? this.isTeam,
      needsUpload: needsUpload ?? this.needsUpload,
      projectHashId: projectHashId ?? this.projectHashId,
      description: description ?? this.description,
      date: date ?? this.date,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      paymentType: paymentType ?? this.paymentType,
      payment: payment ?? this.payment,
      breaks: breaks ?? this.breaks,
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
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (isTeam.present) {
      map['is_team'] = Variable<bool>(isTeam.value);
    }
    if (needsUpload.present) {
      map['needs_upload'] = Variable<bool>(needsUpload.value);
    }
    if (projectHashId.present) {
      map['project_hash_id'] = Variable<String>(projectHashId.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (date.present) {
      map['date'] =
          Variable<String>($RecordingsTable.$converterdate.toSql(date.value));
    }
    if (startTime.present) {
      map['start_time'] = Variable<String>(
          $RecordingsTable.$converterstartTime.toSql(startTime.value));
    }
    if (endTime.present) {
      map['end_time'] = Variable<String>(
          $RecordingsTable.$converterendTimen.toSql(endTime.value));
    }
    if (paymentType.present) {
      map['payment_type'] = Variable<String>(paymentType.value);
    }
    if (payment.present) {
      map['payment'] = Variable<int>(payment.value);
    }
    if (breaks.present) {
      map['breaks'] = Variable<String>(
          $RecordingsTable.$converterbreaks.toSql(breaks.value));
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RecordingsCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('description: $description, ')
          ..write('date: $date, ')
          ..write('startTime: $startTime, ')
          ..write('endTime: $endTime, ')
          ..write('paymentType: $paymentType, ')
          ..write('payment: $payment, ')
          ..write('breaks: $breaks')
          ..write(')'))
        .toString();
  }
}

class $TasksTable extends Tasks with TableInfo<$TasksTable, Task> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TasksTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<int> userId = GeneratedColumn<int>(
      'user_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _isTeamMeta = const VerificationMeta('isTeam');
  @override
  late final GeneratedColumn<bool> isTeam = GeneratedColumn<bool>(
      'is_team', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_team" IN (0, 1))'),
      defaultValue: const Constant(false));
  static const VerificationMeta _needsUploadMeta =
      const VerificationMeta('needsUpload');
  @override
  late final GeneratedColumn<bool> needsUpload = GeneratedColumn<bool>(
      'needs_upload', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("needs_upload" IN (0, 1))'),
      defaultValue: const Constant(true));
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
  static const VerificationMeta _completeDateMeta =
      const VerificationMeta('completeDate');
  @override
  late final GeneratedColumn<DateTime> completeDate = GeneratedColumn<DateTime>(
      'complete_date', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _projectHashIdMeta =
      const VerificationMeta('projectHashId');
  @override
  late final GeneratedColumn<String> projectHashId = GeneratedColumn<String>(
      'project_hash_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, String> beginDate =
      GeneratedColumn<String>('begin_date', aliasedName, true,
              type: DriftSqlType.string, requiredDuringInsert: false)
          .withConverter<DateTime?>($TasksTable.$converterbeginDaten);
  @override
  late final GeneratedColumnWithTypeConverter<DateTime?, String> dueDate =
      GeneratedColumn<String>('due_date', aliasedName, true,
              type: DriftSqlType.string, requiredDuringInsert: false)
          .withConverter<DateTime?>($TasksTable.$converterdueDaten);
  static const VerificationMeta _reminderDateMeta =
      const VerificationMeta('reminderDate');
  @override
  late final GeneratedColumn<DateTime> reminderDate = GeneratedColumn<DateTime>(
      'reminder_date', aliasedName, true,
      type: DriftSqlType.dateTime, requiredDuringInsert: false);
  static const VerificationMeta _priorityMeta =
      const VerificationMeta('priority');
  @override
  late final GeneratedColumn<int> priority = GeneratedColumn<int>(
      'priority', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  @override
  late final GeneratedColumnWithTypeConverter<List<String>, String> tags =
      GeneratedColumn<String>('tags', aliasedName, false,
              type: DriftSqlType.string,
              requiredDuringInsert: false,
              defaultValue: const Constant('[]'))
          .withConverter<List<String>>($TasksTable.$convertertags);
  static const VerificationMeta _assignedToMeta =
      const VerificationMeta('assignedTo');
  @override
  late final GeneratedColumn<int> assignedTo = GeneratedColumn<int>(
      'assigned_to', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        lastChange,
        syncIdHash,
        userId,
        isTeam,
        needsUpload,
        title,
        description,
        isDone,
        completeDate,
        projectHashId,
        beginDate,
        dueDate,
        reminderDate,
        priority,
        sortOrder,
        tags,
        assignedTo
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'tasks';
  @override
  VerificationContext validateIntegrity(Insertable<Task> instance,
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
    if (data.containsKey('user_id')) {
      context.handle(_userIdMeta,
          userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta));
    }
    if (data.containsKey('is_team')) {
      context.handle(_isTeamMeta,
          isTeam.isAcceptableOrUnknown(data['is_team']!, _isTeamMeta));
    }
    if (data.containsKey('needs_upload')) {
      context.handle(
          _needsUploadMeta,
          needsUpload.isAcceptableOrUnknown(
              data['needs_upload']!, _needsUploadMeta));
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
    if (data.containsKey('complete_date')) {
      context.handle(
          _completeDateMeta,
          completeDate.isAcceptableOrUnknown(
              data['complete_date']!, _completeDateMeta));
    }
    if (data.containsKey('project_hash_id')) {
      context.handle(
          _projectHashIdMeta,
          projectHashId.isAcceptableOrUnknown(
              data['project_hash_id']!, _projectHashIdMeta));
    } else if (isInserting) {
      context.missing(_projectHashIdMeta);
    }
    if (data.containsKey('reminder_date')) {
      context.handle(
          _reminderDateMeta,
          reminderDate.isAcceptableOrUnknown(
              data['reminder_date']!, _reminderDateMeta));
    }
    if (data.containsKey('priority')) {
      context.handle(_priorityMeta,
          priority.isAcceptableOrUnknown(data['priority']!, _priorityMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('assigned_to')) {
      context.handle(
          _assignedToMeta,
          assignedTo.isAcceptableOrUnknown(
              data['assigned_to']!, _assignedToMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Task map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Task(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lastChange: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}last_change'])!,
      syncIdHash: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sync_id_hash'])!,
      userId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}user_id']),
      isTeam: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_team'])!,
      needsUpload: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}needs_upload'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      isDone: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_done'])!,
      completeDate: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}complete_date']),
      projectHashId: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}project_hash_id'])!,
      beginDate: $TasksTable.$converterbeginDaten.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}begin_date'])),
      dueDate: $TasksTable.$converterdueDaten.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}due_date'])),
      reminderDate: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}reminder_date']),
      priority: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}priority'])!,
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      tags: $TasksTable.$convertertags.fromSql(attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tags'])!),
      assignedTo: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}assigned_to']),
    );
  }

  @override
  $TasksTable createAlias(String alias) {
    return $TasksTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DateTime, String, String> $converterbeginDate =
      const DateConverter();
  static JsonTypeConverter2<DateTime?, String?, String?> $converterbeginDaten =
      JsonTypeConverter2.asNullable($converterbeginDate);
  static JsonTypeConverter2<DateTime, String, String> $converterdueDate =
      const DateConverter();
  static JsonTypeConverter2<DateTime?, String?, String?> $converterdueDaten =
      JsonTypeConverter2.asNullable($converterdueDate);
  static JsonTypeConverter2<List<String>, String, List<dynamic>>
      $convertertags = const StringListConverter();
}

class Task extends DataClass implements Insertable<Task> {
  final int id;
  final DateTime lastChange;
  final String syncIdHash;
  final int? userId;
  final bool isTeam;
  final bool needsUpload;
  final String title;
  final String description;
  final bool isDone;
  final DateTime? completeDate;
  final String projectHashId;
  final DateTime? beginDate;
  final DateTime? dueDate;
  final DateTime? reminderDate;
  final int priority;
  final int sortOrder;
  final List<String> tags;
  final int? assignedTo;
  const Task(
      {required this.id,
      required this.lastChange,
      required this.syncIdHash,
      this.userId,
      required this.isTeam,
      required this.needsUpload,
      required this.title,
      required this.description,
      required this.isDone,
      this.completeDate,
      required this.projectHashId,
      this.beginDate,
      this.dueDate,
      this.reminderDate,
      required this.priority,
      required this.sortOrder,
      required this.tags,
      this.assignedTo});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['last_change'] = Variable<DateTime>(lastChange);
    map['sync_id_hash'] = Variable<String>(syncIdHash);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<int>(userId);
    }
    map['is_team'] = Variable<bool>(isTeam);
    map['needs_upload'] = Variable<bool>(needsUpload);
    map['title'] = Variable<String>(title);
    map['description'] = Variable<String>(description);
    map['is_done'] = Variable<bool>(isDone);
    if (!nullToAbsent || completeDate != null) {
      map['complete_date'] = Variable<DateTime>(completeDate);
    }
    map['project_hash_id'] = Variable<String>(projectHashId);
    if (!nullToAbsent || beginDate != null) {
      map['begin_date'] =
          Variable<String>($TasksTable.$converterbeginDaten.toSql(beginDate));
    }
    if (!nullToAbsent || dueDate != null) {
      map['due_date'] =
          Variable<String>($TasksTable.$converterdueDaten.toSql(dueDate));
    }
    if (!nullToAbsent || reminderDate != null) {
      map['reminder_date'] = Variable<DateTime>(reminderDate);
    }
    map['priority'] = Variable<int>(priority);
    map['sort_order'] = Variable<int>(sortOrder);
    {
      map['tags'] = Variable<String>($TasksTable.$convertertags.toSql(tags));
    }
    if (!nullToAbsent || assignedTo != null) {
      map['assigned_to'] = Variable<int>(assignedTo);
    }
    return map;
  }

  TasksCompanion toCompanion(bool nullToAbsent) {
    return TasksCompanion(
      id: Value(id),
      lastChange: Value(lastChange),
      syncIdHash: Value(syncIdHash),
      userId:
          userId == null && nullToAbsent ? const Value.absent() : Value(userId),
      isTeam: Value(isTeam),
      needsUpload: Value(needsUpload),
      title: Value(title),
      description: Value(description),
      isDone: Value(isDone),
      completeDate: completeDate == null && nullToAbsent
          ? const Value.absent()
          : Value(completeDate),
      projectHashId: Value(projectHashId),
      beginDate: beginDate == null && nullToAbsent
          ? const Value.absent()
          : Value(beginDate),
      dueDate: dueDate == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDate),
      reminderDate: reminderDate == null && nullToAbsent
          ? const Value.absent()
          : Value(reminderDate),
      priority: Value(priority),
      sortOrder: Value(sortOrder),
      tags: Value(tags),
      assignedTo: assignedTo == null && nullToAbsent
          ? const Value.absent()
          : Value(assignedTo),
    );
  }

  factory Task.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Task(
      id: serializer.fromJson<int>(json['id']),
      lastChange: serializer.fromJson<DateTime>(json['lastChange']),
      syncIdHash: serializer.fromJson<String>(json['syncIdHash']),
      userId: serializer.fromJson<int?>(json['userId']),
      isTeam: serializer.fromJson<bool>(json['isTeam']),
      needsUpload: serializer.fromJson<bool>(json['needsUpload']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String>(json['description']),
      isDone: serializer.fromJson<bool>(json['isDone']),
      completeDate: serializer.fromJson<DateTime?>(json['completeDate']),
      projectHashId: serializer.fromJson<String>(json['projectId']),
      beginDate: $TasksTable.$converterbeginDaten
          .fromJson(serializer.fromJson<String?>(json['beginDate'])),
      dueDate: $TasksTable.$converterdueDaten
          .fromJson(serializer.fromJson<String?>(json['dueDate'])),
      reminderDate: serializer.fromJson<DateTime?>(json['reminderDate']),
      priority: serializer.fromJson<int>(json['priority']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      tags: $TasksTable.$convertertags
          .fromJson(serializer.fromJson<List<dynamic>>(json['tags'])),
      assignedTo: serializer.fromJson<int?>(json['assignedTo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lastChange': serializer.toJson<DateTime>(lastChange),
      'syncIdHash': serializer.toJson<String>(syncIdHash),
      'userId': serializer.toJson<int?>(userId),
      'isTeam': serializer.toJson<bool>(isTeam),
      'needsUpload': serializer.toJson<bool>(needsUpload),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String>(description),
      'isDone': serializer.toJson<bool>(isDone),
      'completeDate': serializer.toJson<DateTime?>(completeDate),
      'projectId': serializer.toJson<String>(projectHashId),
      'beginDate': serializer
          .toJson<String?>($TasksTable.$converterbeginDaten.toJson(beginDate)),
      'dueDate': serializer
          .toJson<String?>($TasksTable.$converterdueDaten.toJson(dueDate)),
      'reminderDate': serializer.toJson<DateTime?>(reminderDate),
      'priority': serializer.toJson<int>(priority),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'tags': serializer
          .toJson<List<dynamic>>($TasksTable.$convertertags.toJson(tags)),
      'assignedTo': serializer.toJson<int?>(assignedTo),
    };
  }

  Task copyWith(
          {int? id,
          DateTime? lastChange,
          String? syncIdHash,
          Value<int?> userId = const Value.absent(),
          bool? isTeam,
          bool? needsUpload,
          String? title,
          String? description,
          bool? isDone,
          Value<DateTime?> completeDate = const Value.absent(),
          String? projectHashId,
          Value<DateTime?> beginDate = const Value.absent(),
          Value<DateTime?> dueDate = const Value.absent(),
          Value<DateTime?> reminderDate = const Value.absent(),
          int? priority,
          int? sortOrder,
          List<String>? tags,
          Value<int?> assignedTo = const Value.absent()}) =>
      Task(
        id: id ?? this.id,
        lastChange: lastChange ?? this.lastChange,
        syncIdHash: syncIdHash ?? this.syncIdHash,
        userId: userId.present ? userId.value : this.userId,
        isTeam: isTeam ?? this.isTeam,
        needsUpload: needsUpload ?? this.needsUpload,
        title: title ?? this.title,
        description: description ?? this.description,
        isDone: isDone ?? this.isDone,
        completeDate:
            completeDate.present ? completeDate.value : this.completeDate,
        projectHashId: projectHashId ?? this.projectHashId,
        beginDate: beginDate.present ? beginDate.value : this.beginDate,
        dueDate: dueDate.present ? dueDate.value : this.dueDate,
        reminderDate:
            reminderDate.present ? reminderDate.value : this.reminderDate,
        priority: priority ?? this.priority,
        sortOrder: sortOrder ?? this.sortOrder,
        tags: tags ?? this.tags,
        assignedTo: assignedTo.present ? assignedTo.value : this.assignedTo,
      );
  Task copyWithCompanion(TasksCompanion data) {
    return Task(
      id: data.id.present ? data.id.value : this.id,
      lastChange:
          data.lastChange.present ? data.lastChange.value : this.lastChange,
      syncIdHash:
          data.syncIdHash.present ? data.syncIdHash.value : this.syncIdHash,
      userId: data.userId.present ? data.userId.value : this.userId,
      isTeam: data.isTeam.present ? data.isTeam.value : this.isTeam,
      needsUpload:
          data.needsUpload.present ? data.needsUpload.value : this.needsUpload,
      title: data.title.present ? data.title.value : this.title,
      description:
          data.description.present ? data.description.value : this.description,
      isDone: data.isDone.present ? data.isDone.value : this.isDone,
      completeDate: data.completeDate.present
          ? data.completeDate.value
          : this.completeDate,
      projectHashId: data.projectHashId.present
          ? data.projectHashId.value
          : this.projectHashId,
      beginDate: data.beginDate.present ? data.beginDate.value : this.beginDate,
      dueDate: data.dueDate.present ? data.dueDate.value : this.dueDate,
      reminderDate: data.reminderDate.present
          ? data.reminderDate.value
          : this.reminderDate,
      priority: data.priority.present ? data.priority.value : this.priority,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      tags: data.tags.present ? data.tags.value : this.tags,
      assignedTo:
          data.assignedTo.present ? data.assignedTo.value : this.assignedTo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Task(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isDone: $isDone, ')
          ..write('completeDate: $completeDate, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('beginDate: $beginDate, ')
          ..write('dueDate: $dueDate, ')
          ..write('reminderDate: $reminderDate, ')
          ..write('priority: $priority, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('tags: $tags, ')
          ..write('assignedTo: $assignedTo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      lastChange,
      syncIdHash,
      userId,
      isTeam,
      needsUpload,
      title,
      description,
      isDone,
      completeDate,
      projectHashId,
      beginDate,
      dueDate,
      reminderDate,
      priority,
      sortOrder,
      tags,
      assignedTo);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Task &&
          other.id == this.id &&
          other.lastChange == this.lastChange &&
          other.syncIdHash == this.syncIdHash &&
          other.userId == this.userId &&
          other.isTeam == this.isTeam &&
          other.needsUpload == this.needsUpload &&
          other.title == this.title &&
          other.description == this.description &&
          other.isDone == this.isDone &&
          other.completeDate == this.completeDate &&
          other.projectHashId == this.projectHashId &&
          other.beginDate == this.beginDate &&
          other.dueDate == this.dueDate &&
          other.reminderDate == this.reminderDate &&
          other.priority == this.priority &&
          other.sortOrder == this.sortOrder &&
          other.tags == this.tags &&
          other.assignedTo == this.assignedTo);
}

class TasksCompanion extends UpdateCompanion<Task> {
  final Value<int> id;
  final Value<DateTime> lastChange;
  final Value<String> syncIdHash;
  final Value<int?> userId;
  final Value<bool> isTeam;
  final Value<bool> needsUpload;
  final Value<String> title;
  final Value<String> description;
  final Value<bool> isDone;
  final Value<DateTime?> completeDate;
  final Value<String> projectHashId;
  final Value<DateTime?> beginDate;
  final Value<DateTime?> dueDate;
  final Value<DateTime?> reminderDate;
  final Value<int> priority;
  final Value<int> sortOrder;
  final Value<List<String>> tags;
  final Value<int?> assignedTo;
  const TasksCompanion({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.isDone = const Value.absent(),
    this.completeDate = const Value.absent(),
    this.projectHashId = const Value.absent(),
    this.beginDate = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.reminderDate = const Value.absent(),
    this.priority = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.tags = const Value.absent(),
    this.assignedTo = const Value.absent(),
  });
  TasksCompanion.insert({
    this.id = const Value.absent(),
    this.lastChange = const Value.absent(),
    this.syncIdHash = const Value.absent(),
    this.userId = const Value.absent(),
    this.isTeam = const Value.absent(),
    this.needsUpload = const Value.absent(),
    required String title,
    this.description = const Value.absent(),
    this.isDone = const Value.absent(),
    this.completeDate = const Value.absent(),
    required String projectHashId,
    this.beginDate = const Value.absent(),
    this.dueDate = const Value.absent(),
    this.reminderDate = const Value.absent(),
    this.priority = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.tags = const Value.absent(),
    this.assignedTo = const Value.absent(),
  })  : title = Value(title),
        projectHashId = Value(projectHashId);
  static Insertable<Task> custom({
    Expression<int>? id,
    Expression<DateTime>? lastChange,
    Expression<String>? syncIdHash,
    Expression<int>? userId,
    Expression<bool>? isTeam,
    Expression<bool>? needsUpload,
    Expression<String>? title,
    Expression<String>? description,
    Expression<bool>? isDone,
    Expression<DateTime>? completeDate,
    Expression<String>? projectHashId,
    Expression<String>? beginDate,
    Expression<String>? dueDate,
    Expression<DateTime>? reminderDate,
    Expression<int>? priority,
    Expression<int>? sortOrder,
    Expression<String>? tags,
    Expression<int>? assignedTo,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lastChange != null) 'last_change': lastChange,
      if (syncIdHash != null) 'sync_id_hash': syncIdHash,
      if (userId != null) 'user_id': userId,
      if (isTeam != null) 'is_team': isTeam,
      if (needsUpload != null) 'needs_upload': needsUpload,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (isDone != null) 'is_done': isDone,
      if (completeDate != null) 'complete_date': completeDate,
      if (projectHashId != null) 'project_hash_id': projectHashId,
      if (beginDate != null) 'begin_date': beginDate,
      if (dueDate != null) 'due_date': dueDate,
      if (reminderDate != null) 'reminder_date': reminderDate,
      if (priority != null) 'priority': priority,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (tags != null) 'tags': tags,
      if (assignedTo != null) 'assigned_to': assignedTo,
    });
  }

  TasksCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? lastChange,
      Value<String>? syncIdHash,
      Value<int?>? userId,
      Value<bool>? isTeam,
      Value<bool>? needsUpload,
      Value<String>? title,
      Value<String>? description,
      Value<bool>? isDone,
      Value<DateTime?>? completeDate,
      Value<String>? projectHashId,
      Value<DateTime?>? beginDate,
      Value<DateTime?>? dueDate,
      Value<DateTime?>? reminderDate,
      Value<int>? priority,
      Value<int>? sortOrder,
      Value<List<String>>? tags,
      Value<int?>? assignedTo}) {
    return TasksCompanion(
      id: id ?? this.id,
      lastChange: lastChange ?? this.lastChange,
      syncIdHash: syncIdHash ?? this.syncIdHash,
      userId: userId ?? this.userId,
      isTeam: isTeam ?? this.isTeam,
      needsUpload: needsUpload ?? this.needsUpload,
      title: title ?? this.title,
      description: description ?? this.description,
      isDone: isDone ?? this.isDone,
      completeDate: completeDate ?? this.completeDate,
      projectHashId: projectHashId ?? this.projectHashId,
      beginDate: beginDate ?? this.beginDate,
      dueDate: dueDate ?? this.dueDate,
      reminderDate: reminderDate ?? this.reminderDate,
      priority: priority ?? this.priority,
      sortOrder: sortOrder ?? this.sortOrder,
      tags: tags ?? this.tags,
      assignedTo: assignedTo ?? this.assignedTo,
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
    if (userId.present) {
      map['user_id'] = Variable<int>(userId.value);
    }
    if (isTeam.present) {
      map['is_team'] = Variable<bool>(isTeam.value);
    }
    if (needsUpload.present) {
      map['needs_upload'] = Variable<bool>(needsUpload.value);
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
    if (completeDate.present) {
      map['complete_date'] = Variable<DateTime>(completeDate.value);
    }
    if (projectHashId.present) {
      map['project_hash_id'] = Variable<String>(projectHashId.value);
    }
    if (beginDate.present) {
      map['begin_date'] = Variable<String>(
          $TasksTable.$converterbeginDaten.toSql(beginDate.value));
    }
    if (dueDate.present) {
      map['due_date'] =
          Variable<String>($TasksTable.$converterdueDaten.toSql(dueDate.value));
    }
    if (reminderDate.present) {
      map['reminder_date'] = Variable<DateTime>(reminderDate.value);
    }
    if (priority.present) {
      map['priority'] = Variable<int>(priority.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (tags.present) {
      map['tags'] =
          Variable<String>($TasksTable.$convertertags.toSql(tags.value));
    }
    if (assignedTo.present) {
      map['assigned_to'] = Variable<int>(assignedTo.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TasksCompanion(')
          ..write('id: $id, ')
          ..write('lastChange: $lastChange, ')
          ..write('syncIdHash: $syncIdHash, ')
          ..write('userId: $userId, ')
          ..write('isTeam: $isTeam, ')
          ..write('needsUpload: $needsUpload, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('isDone: $isDone, ')
          ..write('completeDate: $completeDate, ')
          ..write('projectHashId: $projectHashId, ')
          ..write('beginDate: $beginDate, ')
          ..write('dueDate: $dueDate, ')
          ..write('reminderDate: $reminderDate, ')
          ..write('priority: $priority, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('tags: $tags, ')
          ..write('assignedTo: $assignedTo')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings with TableInfo<$SettingsTable, Setting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
      'key', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
      'value', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(Insertable<Setting> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
          _keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
          _valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Setting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Setting(
      key: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class Setting extends DataClass implements Insertable<Setting> {
  final String key;
  final String value;
  const Setting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(
      key: Value(key),
      value: Value(value),
    );
  }

  factory Setting.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Setting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  Setting copyWith({String? key, String? value}) => Setting(
        key: key ?? this.key,
        value: value ?? this.value,
      );
  Setting copyWithCompanion(SettingsCompanion data) {
    return Setting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Setting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Setting && other.key == this.key && other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<Setting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  })  : key = Value(key),
        value = Value(value);
  static Insertable<Setting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith(
      {Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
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

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $ProjectsTable projects = $ProjectsTable(this);
  late final Trigger projectsBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS projects_before_update BEFORE UPDATE ON projects BEGIN UPDATE projects SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id; END',
      'projects_before_update');
  late final $TimeblocksTable timeblocks = $TimeblocksTable(this);
  late final Trigger timeblocksBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS timeblocks_before_update BEFORE UPDATE ON timeblocks BEGIN UPDATE timeblocks SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id; END',
      'timeblocks_before_update');
  late final $RecordingsTable recordings = $RecordingsTable(this);
  late final Trigger recordingsBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS recordings_before_update BEFORE UPDATE ON recordings BEGIN UPDATE recordings SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id; END',
      'recordings_before_update');
  late final $TasksTable tasks = $TasksTable(this);
  late final Trigger tasksBeforeUpdate = Trigger(
      'CREATE TRIGGER IF NOT EXISTS tasks_before_update BEFORE UPDATE ON tasks BEGIN UPDATE tasks SET last_change = strftime(\'%s\', \'now\') WHERE id = OLD.id; END',
      'tasks_before_update');
  late final Trigger projectsAfterDelete = Trigger(
      'CREATE TRIGGER IF NOT EXISTS projects_after_delete AFTER DELETE ON projects BEGIN DELETE FROM timeblocks WHERE project_hash_id = OLD.sync_id_hash; DELETE FROM recordings WHERE project_hash_id = OLD.sync_id_hash; DELETE FROM tasks WHERE project_hash_id = OLD.sync_id_hash; END',
      'projects_after_delete');
  late final $SettingsTable settings = $SettingsTable(this);
  late final $DeletionsTable deletions = $DeletionsTable(this);
  late final Index projectsSyncIdHash = Index('projects_sync_id_hash',
      'CREATE UNIQUE INDEX projects_sync_id_hash ON projects (sync_id_hash)');
  late final Index timeblocksSyncIdHash = Index('timeblocks_sync_id_hash',
      'CREATE UNIQUE INDEX timeblocks_sync_id_hash ON timeblocks (sync_id_hash)');
  late final Index recordingsSyncIdHash = Index('recordings_sync_id_hash',
      'CREATE UNIQUE INDEX recordings_sync_id_hash ON recordings (sync_id_hash)');
  late final Index tasksSyncIdHash = Index('tasks_sync_id_hash',
      'CREATE UNIQUE INDEX tasks_sync_id_hash ON tasks (sync_id_hash)');
  late final RecordingDao recordingDao = RecordingDao(this as AppDatabase);
  late final TimeblockDao timeblockDao = TimeblockDao(this as AppDatabase);
  late final ProjectDao projectDao = ProjectDao(this as AppDatabase);
  late final TaskDao taskDao = TaskDao(this as AppDatabase);
  late final SettingsDao settingsDao = SettingsDao(this as AppDatabase);
  late final DeletionDao deletionDao = DeletionDao(this as AppDatabase);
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
        tasks,
        tasksBeforeUpdate,
        projectsAfterDelete,
        settings,
        deletions,
        projectsSyncIdHash,
        timeblocksSyncIdHash,
        recordingsSyncIdHash,
        tasksSyncIdHash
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
            on: TableUpdateQuery.onTableName('tasks',
                limitUpdateKind: UpdateKind.update),
            result: [
              TableUpdate('tasks', kind: UpdateKind.update),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('projects',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('timeblocks', kind: UpdateKind.delete),
              TableUpdate('recordings', kind: UpdateKind.delete),
              TableUpdate('tasks', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
}

typedef $$ProjectsTableCreateCompanionBuilder = ProjectsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  required String name,
  required Color color,
  Value<String> defaultPaymentType,
  Value<int?> defaultPayment,
  Value<int?> autoBreakAfter,
  Value<int?> autoBreakDuration,
});
typedef $$ProjectsTableUpdateCompanionBuilder = ProjectsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  Value<String> name,
  Value<Color> color,
  Value<String> defaultPaymentType,
  Value<int?> defaultPayment,
  Value<int?> autoBreakAfter,
  Value<int?> autoBreakDuration,
});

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

  ColumnFilters<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<Color, Color, int> get color =>
      $composableBuilder(
          column: $table.color,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get defaultPaymentType => $composableBuilder(
      column: $table.defaultPaymentType,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get defaultPayment => $composableBuilder(
      column: $table.defaultPayment,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get autoBreakAfter => $composableBuilder(
      column: $table.autoBreakAfter,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get autoBreakDuration => $composableBuilder(
      column: $table.autoBreakDuration,
      builder: (column) => ColumnFilters(column));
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

  ColumnOrderings<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get color => $composableBuilder(
      column: $table.color, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get defaultPaymentType => $composableBuilder(
      column: $table.defaultPaymentType,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get defaultPayment => $composableBuilder(
      column: $table.defaultPayment,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get autoBreakAfter => $composableBuilder(
      column: $table.autoBreakAfter,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get autoBreakDuration => $composableBuilder(
      column: $table.autoBreakDuration,
      builder: (column) => ColumnOrderings(column));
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

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<bool> get isTeam =>
      $composableBuilder(column: $table.isTeam, builder: (column) => column);

  GeneratedColumn<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumnWithTypeConverter<Color, int> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<String> get defaultPaymentType => $composableBuilder(
      column: $table.defaultPaymentType, builder: (column) => column);

  GeneratedColumn<int> get defaultPayment => $composableBuilder(
      column: $table.defaultPayment, builder: (column) => column);

  GeneratedColumn<int> get autoBreakAfter => $composableBuilder(
      column: $table.autoBreakAfter, builder: (column) => column);

  GeneratedColumn<int> get autoBreakDuration => $composableBuilder(
      column: $table.autoBreakDuration, builder: (column) => column);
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
    (Project, BaseReferences<_$AppDatabase, $ProjectsTable, Project>),
    Project,
    PrefetchHooks Function()> {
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
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<Color> color = const Value.absent(),
            Value<String> defaultPaymentType = const Value.absent(),
            Value<int?> defaultPayment = const Value.absent(),
            Value<int?> autoBreakAfter = const Value.absent(),
            Value<int?> autoBreakDuration = const Value.absent(),
          }) =>
              ProjectsCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            name: name,
            color: color,
            defaultPaymentType: defaultPaymentType,
            defaultPayment: defaultPayment,
            autoBreakAfter: autoBreakAfter,
            autoBreakDuration: autoBreakDuration,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            required String name,
            required Color color,
            Value<String> defaultPaymentType = const Value.absent(),
            Value<int?> defaultPayment = const Value.absent(),
            Value<int?> autoBreakAfter = const Value.absent(),
            Value<int?> autoBreakDuration = const Value.absent(),
          }) =>
              ProjectsCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            name: name,
            color: color,
            defaultPaymentType: defaultPaymentType,
            defaultPayment: defaultPayment,
            autoBreakAfter: autoBreakAfter,
            autoBreakDuration: autoBreakDuration,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$ProjectsTable, Project>(table),
                    BaseReferences<_$AppDatabase, $ProjectsTable, Project>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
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
    (Project, BaseReferences<_$AppDatabase, $ProjectsTable, Project>),
    Project,
    PrefetchHooks Function()>;
typedef $$TimeblocksTableCreateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  Value<String?> description,
  required DateTime date,
  required TimeOfDay startTime,
  required TimeOfDay endTime,
  required String recurrence,
  Value<String?> weekdays,
  Value<DateTime?> endRecurrence,
  required String projectHashId,
  Value<String?> overrideFor,
  Value<List<DateTime>> exceptionDates,
  Value<bool> hasFloatingNotification,
});
typedef $$TimeblocksTableUpdateCompanionBuilder = TimeblocksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  Value<String?> description,
  Value<DateTime> date,
  Value<TimeOfDay> startTime,
  Value<TimeOfDay> endTime,
  Value<String> recurrence,
  Value<String?> weekdays,
  Value<DateTime?> endRecurrence,
  Value<String> projectHashId,
  Value<String?> overrideFor,
  Value<List<DateTime>> exceptionDates,
  Value<bool> hasFloatingNotification,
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

  ColumnFilters<DateTime> get lastChange => $composableBuilder(
      column: $table.lastChange, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get syncIdHash => $composableBuilder(
      column: $table.syncIdHash, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DateTime, DateTime, String> get date =>
      $composableBuilder(
          column: $table.date,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<TimeOfDay, TimeOfDay, String> get startTime =>
      $composableBuilder(
          column: $table.startTime,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<TimeOfDay, TimeOfDay, String> get endTime =>
      $composableBuilder(
          column: $table.endTime,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get weekdays => $composableBuilder(
      column: $table.weekdays, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DateTime?, DateTime, String>
      get endRecurrence => $composableBuilder(
          column: $table.endRecurrence,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<List<DateTime>, List<DateTime>, String>
      get exceptionDates => $composableBuilder(
          column: $table.exceptionDates,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<bool> get hasFloatingNotification => $composableBuilder(
      column: $table.hasFloatingNotification,
      builder: (column) => ColumnFilters(column));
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

  ColumnOrderings<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get weekdays => $composableBuilder(
      column: $table.weekdays, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get endRecurrence => $composableBuilder(
      column: $table.endRecurrence,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get exceptionDates => $composableBuilder(
      column: $table.exceptionDates,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get hasFloatingNotification => $composableBuilder(
      column: $table.hasFloatingNotification,
      builder: (column) => ColumnOrderings(column));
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

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<bool> get isTeam =>
      $composableBuilder(column: $table.isTeam, builder: (column) => column);

  GeneratedColumn<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumnWithTypeConverter<TimeOfDay, String> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumnWithTypeConverter<TimeOfDay, String> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  GeneratedColumn<String> get recurrence => $composableBuilder(
      column: $table.recurrence, builder: (column) => column);

  GeneratedColumn<String> get weekdays =>
      $composableBuilder(column: $table.weekdays, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, String> get endRecurrence =>
      $composableBuilder(
          column: $table.endRecurrence, builder: (column) => column);

  GeneratedColumn<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => column);

  GeneratedColumn<String> get overrideFor => $composableBuilder(
      column: $table.overrideFor, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<DateTime>, String> get exceptionDates =>
      $composableBuilder(
          column: $table.exceptionDates, builder: (column) => column);

  GeneratedColumn<bool> get hasFloatingNotification => $composableBuilder(
      column: $table.hasFloatingNotification, builder: (column) => column);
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
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            Value<String?> description = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<TimeOfDay> startTime = const Value.absent(),
            Value<TimeOfDay> endTime = const Value.absent(),
            Value<String> recurrence = const Value.absent(),
            Value<String?> weekdays = const Value.absent(),
            Value<DateTime?> endRecurrence = const Value.absent(),
            Value<String> projectHashId = const Value.absent(),
            Value<String?> overrideFor = const Value.absent(),
            Value<List<DateTime>> exceptionDates = const Value.absent(),
            Value<bool> hasFloatingNotification = const Value.absent(),
          }) =>
              TimeblocksCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            description: description,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            weekdays: weekdays,
            endRecurrence: endRecurrence,
            projectHashId: projectHashId,
            overrideFor: overrideFor,
            exceptionDates: exceptionDates,
            hasFloatingNotification: hasFloatingNotification,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            Value<String?> description = const Value.absent(),
            required DateTime date,
            required TimeOfDay startTime,
            required TimeOfDay endTime,
            required String recurrence,
            Value<String?> weekdays = const Value.absent(),
            Value<DateTime?> endRecurrence = const Value.absent(),
            required String projectHashId,
            Value<String?> overrideFor = const Value.absent(),
            Value<List<DateTime>> exceptionDates = const Value.absent(),
            Value<bool> hasFloatingNotification = const Value.absent(),
          }) =>
              TimeblocksCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            description: description,
            date: date,
            startTime: startTime,
            endTime: endTime,
            recurrence: recurrence,
            weekdays: weekdays,
            endRecurrence: endRecurrence,
            projectHashId: projectHashId,
            overrideFor: overrideFor,
            exceptionDates: exceptionDates,
            hasFloatingNotification: hasFloatingNotification,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$TimeblocksTable, Timeblock>(table),
                    BaseReferences<_$AppDatabase, $TimeblocksTable, Timeblock>(
                        db, table, e)
                  ))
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
typedef $$RecordingsTableCreateCompanionBuilder = RecordingsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  required String projectHashId,
  Value<String?> description,
  required DateTime date,
  required WallTime startTime,
  Value<WallTime?> endTime,
  Value<String> paymentType,
  Value<int?> payment,
  Value<List<RecordingBreak>> breaks,
});
typedef $$RecordingsTableUpdateCompanionBuilder = RecordingsCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  Value<String> projectHashId,
  Value<String?> description,
  Value<DateTime> date,
  Value<WallTime> startTime,
  Value<WallTime?> endTime,
  Value<String> paymentType,
  Value<int?> payment,
  Value<List<RecordingBreak>> breaks,
});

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

  ColumnFilters<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DateTime, DateTime, String> get date =>
      $composableBuilder(
          column: $table.date,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<WallTime, WallTime, String> get startTime =>
      $composableBuilder(
          column: $table.startTime,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<WallTime?, WallTime, String> get endTime =>
      $composableBuilder(
          column: $table.endTime,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get paymentType => $composableBuilder(
      column: $table.paymentType, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get payment => $composableBuilder(
      column: $table.payment, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<List<RecordingBreak>, List<RecordingBreak>,
          String>
      get breaks => $composableBuilder(
          column: $table.breaks,
          builder: (column) => ColumnWithTypeConverterFilters(column));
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

  ColumnOrderings<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get startTime => $composableBuilder(
      column: $table.startTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get endTime => $composableBuilder(
      column: $table.endTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get paymentType => $composableBuilder(
      column: $table.paymentType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get payment => $composableBuilder(
      column: $table.payment, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get breaks => $composableBuilder(
      column: $table.breaks, builder: (column) => ColumnOrderings(column));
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

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<bool> get isTeam =>
      $composableBuilder(column: $table.isTeam, builder: (column) => column);

  GeneratedColumn<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => column);

  GeneratedColumn<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime, String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumnWithTypeConverter<WallTime, String> get startTime =>
      $composableBuilder(column: $table.startTime, builder: (column) => column);

  GeneratedColumnWithTypeConverter<WallTime?, String> get endTime =>
      $composableBuilder(column: $table.endTime, builder: (column) => column);

  GeneratedColumn<String> get paymentType => $composableBuilder(
      column: $table.paymentType, builder: (column) => column);

  GeneratedColumn<int> get payment =>
      $composableBuilder(column: $table.payment, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<RecordingBreak>, String> get breaks =>
      $composableBuilder(column: $table.breaks, builder: (column) => column);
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
    (Recording, BaseReferences<_$AppDatabase, $RecordingsTable, Recording>),
    Recording,
    PrefetchHooks Function()> {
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
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            Value<String> projectHashId = const Value.absent(),
            Value<String?> description = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<WallTime> startTime = const Value.absent(),
            Value<WallTime?> endTime = const Value.absent(),
            Value<String> paymentType = const Value.absent(),
            Value<int?> payment = const Value.absent(),
            Value<List<RecordingBreak>> breaks = const Value.absent(),
          }) =>
              RecordingsCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            projectHashId: projectHashId,
            description: description,
            date: date,
            startTime: startTime,
            endTime: endTime,
            paymentType: paymentType,
            payment: payment,
            breaks: breaks,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            required String projectHashId,
            Value<String?> description = const Value.absent(),
            required DateTime date,
            required WallTime startTime,
            Value<WallTime?> endTime = const Value.absent(),
            Value<String> paymentType = const Value.absent(),
            Value<int?> payment = const Value.absent(),
            Value<List<RecordingBreak>> breaks = const Value.absent(),
          }) =>
              RecordingsCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            projectHashId: projectHashId,
            description: description,
            date: date,
            startTime: startTime,
            endTime: endTime,
            paymentType: paymentType,
            payment: payment,
            breaks: breaks,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$RecordingsTable, Recording>(table),
                    BaseReferences<_$AppDatabase, $RecordingsTable, Recording>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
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
    (Recording, BaseReferences<_$AppDatabase, $RecordingsTable, Recording>),
    Recording,
    PrefetchHooks Function()>;
typedef $$TasksTableCreateCompanionBuilder = TasksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  required String title,
  Value<String> description,
  Value<bool> isDone,
  Value<DateTime?> completeDate,
  required String projectHashId,
  Value<DateTime?> beginDate,
  Value<DateTime?> dueDate,
  Value<DateTime?> reminderDate,
  Value<int> priority,
  Value<int> sortOrder,
  Value<List<String>> tags,
  Value<int?> assignedTo,
});
typedef $$TasksTableUpdateCompanionBuilder = TasksCompanion Function({
  Value<int> id,
  Value<DateTime> lastChange,
  Value<String> syncIdHash,
  Value<int?> userId,
  Value<bool> isTeam,
  Value<bool> needsUpload,
  Value<String> title,
  Value<String> description,
  Value<bool> isDone,
  Value<DateTime?> completeDate,
  Value<String> projectHashId,
  Value<DateTime?> beginDate,
  Value<DateTime?> dueDate,
  Value<DateTime?> reminderDate,
  Value<int> priority,
  Value<int> sortOrder,
  Value<List<String>> tags,
  Value<int?> assignedTo,
});

class $$TasksTableFilterComposer extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableFilterComposer({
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

  ColumnFilters<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isDone => $composableBuilder(
      column: $table.isDone, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get completeDate => $composableBuilder(
      column: $table.completeDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<DateTime?, DateTime, String> get beginDate =>
      $composableBuilder(
          column: $table.beginDate,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnWithTypeConverterFilters<DateTime?, DateTime, String> get dueDate =>
      $composableBuilder(
          column: $table.dueDate,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<DateTime> get reminderDate => $composableBuilder(
      column: $table.reminderDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get priority => $composableBuilder(
      column: $table.priority, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<List<String>, List<String>, String> get tags =>
      $composableBuilder(
          column: $table.tags,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<int> get assignedTo => $composableBuilder(
      column: $table.assignedTo, builder: (column) => ColumnFilters(column));
}

class $$TasksTableOrderingComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableOrderingComposer({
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

  ColumnOrderings<int> get userId => $composableBuilder(
      column: $table.userId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isTeam => $composableBuilder(
      column: $table.isTeam, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isDone => $composableBuilder(
      column: $table.isDone, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get completeDate => $composableBuilder(
      column: $table.completeDate,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get beginDate => $composableBuilder(
      column: $table.beginDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get dueDate => $composableBuilder(
      column: $table.dueDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get reminderDate => $composableBuilder(
      column: $table.reminderDate,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get priority => $composableBuilder(
      column: $table.priority, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tags => $composableBuilder(
      column: $table.tags, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get assignedTo => $composableBuilder(
      column: $table.assignedTo, builder: (column) => ColumnOrderings(column));
}

class $$TasksTableAnnotationComposer
    extends Composer<_$AppDatabase, $TasksTable> {
  $$TasksTableAnnotationComposer({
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

  GeneratedColumn<int> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<bool> get isTeam =>
      $composableBuilder(column: $table.isTeam, builder: (column) => column);

  GeneratedColumn<bool> get needsUpload => $composableBuilder(
      column: $table.needsUpload, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumn<bool> get isDone =>
      $composableBuilder(column: $table.isDone, builder: (column) => column);

  GeneratedColumn<DateTime> get completeDate => $composableBuilder(
      column: $table.completeDate, builder: (column) => column);

  GeneratedColumn<String> get projectHashId => $composableBuilder(
      column: $table.projectHashId, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, String> get beginDate =>
      $composableBuilder(column: $table.beginDate, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DateTime?, String> get dueDate =>
      $composableBuilder(column: $table.dueDate, builder: (column) => column);

  GeneratedColumn<DateTime> get reminderDate => $composableBuilder(
      column: $table.reminderDate, builder: (column) => column);

  GeneratedColumn<int> get priority =>
      $composableBuilder(column: $table.priority, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumnWithTypeConverter<List<String>, String> get tags =>
      $composableBuilder(column: $table.tags, builder: (column) => column);

  GeneratedColumn<int> get assignedTo => $composableBuilder(
      column: $table.assignedTo, builder: (column) => column);
}

class $$TasksTableTableManager extends RootTableManager<
    _$AppDatabase,
    $TasksTable,
    Task,
    $$TasksTableFilterComposer,
    $$TasksTableOrderingComposer,
    $$TasksTableAnnotationComposer,
    $$TasksTableCreateCompanionBuilder,
    $$TasksTableUpdateCompanionBuilder,
    (Task, BaseReferences<_$AppDatabase, $TasksTable, Task>),
    Task,
    PrefetchHooks Function()> {
  $$TasksTableTableManager(_$AppDatabase db, $TasksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TasksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TasksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> description = const Value.absent(),
            Value<bool> isDone = const Value.absent(),
            Value<DateTime?> completeDate = const Value.absent(),
            Value<String> projectHashId = const Value.absent(),
            Value<DateTime?> beginDate = const Value.absent(),
            Value<DateTime?> dueDate = const Value.absent(),
            Value<DateTime?> reminderDate = const Value.absent(),
            Value<int> priority = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<List<String>> tags = const Value.absent(),
            Value<int?> assignedTo = const Value.absent(),
          }) =>
              TasksCompanion(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            title: title,
            description: description,
            isDone: isDone,
            completeDate: completeDate,
            projectHashId: projectHashId,
            beginDate: beginDate,
            dueDate: dueDate,
            reminderDate: reminderDate,
            priority: priority,
            sortOrder: sortOrder,
            tags: tags,
            assignedTo: assignedTo,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> lastChange = const Value.absent(),
            Value<String> syncIdHash = const Value.absent(),
            Value<int?> userId = const Value.absent(),
            Value<bool> isTeam = const Value.absent(),
            Value<bool> needsUpload = const Value.absent(),
            required String title,
            Value<String> description = const Value.absent(),
            Value<bool> isDone = const Value.absent(),
            Value<DateTime?> completeDate = const Value.absent(),
            required String projectHashId,
            Value<DateTime?> beginDate = const Value.absent(),
            Value<DateTime?> dueDate = const Value.absent(),
            Value<DateTime?> reminderDate = const Value.absent(),
            Value<int> priority = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<List<String>> tags = const Value.absent(),
            Value<int?> assignedTo = const Value.absent(),
          }) =>
              TasksCompanion.insert(
            id: id,
            lastChange: lastChange,
            syncIdHash: syncIdHash,
            userId: userId,
            isTeam: isTeam,
            needsUpload: needsUpload,
            title: title,
            description: description,
            isDone: isDone,
            completeDate: completeDate,
            projectHashId: projectHashId,
            beginDate: beginDate,
            dueDate: dueDate,
            reminderDate: reminderDate,
            priority: priority,
            sortOrder: sortOrder,
            tags: tags,
            assignedTo: assignedTo,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$TasksTable, Task>(table),
                    BaseReferences<_$AppDatabase, $TasksTable, Task>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$TasksTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $TasksTable,
    Task,
    $$TasksTableFilterComposer,
    $$TasksTableOrderingComposer,
    $$TasksTableAnnotationComposer,
    $$TasksTableCreateCompanionBuilder,
    $$TasksTableUpdateCompanionBuilder,
    (Task, BaseReferences<_$AppDatabase, $TasksTable, Task>),
    Task,
    PrefetchHooks Function()>;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$SettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $SettingsTable,
    Setting,
    $$SettingsTableFilterComposer,
    $$SettingsTableOrderingComposer,
    $$SettingsTableAnnotationComposer,
    $$SettingsTableCreateCompanionBuilder,
    $$SettingsTableUpdateCompanionBuilder,
    (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
    Setting,
    PrefetchHooks Function()> {
  $$SettingsTableTableManager(_$AppDatabase db, $SettingsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              SettingsCompanion(
            key: key,
            value: value,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) =>
              SettingsCompanion.insert(
            key: key,
            value: value,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable<$SettingsTable, Setting>(table),
                    BaseReferences<_$AppDatabase, $SettingsTable, Setting>(
                        db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$SettingsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $SettingsTable,
    Setting,
    $$SettingsTableFilterComposer,
    $$SettingsTableOrderingComposer,
    $$SettingsTableAnnotationComposer,
    $$SettingsTableCreateCompanionBuilder,
    $$SettingsTableUpdateCompanionBuilder,
    (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
    Setting,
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

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db, _db.projects);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db, _db.timeblocks);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db, _db.recordings);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db, _db.tasks);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db, _db.deletions);
}
