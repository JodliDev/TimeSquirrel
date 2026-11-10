import 'package:drift/drift.dart';

import '../../constants.dart';
import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'timeblock_dao.g.dart';

@DriftAccessor(tables: [Timeblocks], include: {'timeblock_sql.drift'})
class TimeblockDao extends DatabaseAccessor<AppDatabase> with _$TimeblockDaoMixin, SyncableDao<Timeblock> {
  TimeblockDao(super.attachedDatabase);

  Stream<List<Timeblock>> watchAllTimeblocks() {
    return select(timeblocks).watch();
  }

  Stream<List<Timeblock>> watchTimeblocksForDay(DateTime date) {
    return selectTimeblocksForDay(date).watch();
  }

  Future<List<Timeblock>> getAllTimeblocks() {
    return select(timeblocks).get();
  }

  Future<Timeblock?> getTimeblock(int id) {
    return (select(timeblocks)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<int> insertTimeblock(TimeblocksCompanion entry) {
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = entry.overrideFor.value != null
          ? deriveSyncIdHash(entry.overrideFor.value!, formatDate(entry.date.value))
          : calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
    }
    return into(timeblocks).insert(entry);
  }

  Future<int> addTimeblock({
    required String? description,
    required DateTime date,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required String recurrence,
    DateTime? endRecurrence,
    required int projectId,
    String? overrideFor,
  }) {
    return transaction(() async {
      final id = await insertTimeblock(
        TimeblocksCompanion.insert(
          description: Value(description),
          date: normalizeDate(date),
          startTime: startTime,
          endTime: endTime,
          recurrence: recurrence,
          endRecurrence: Value(endRecurrence == null ? null : normalizeDate(endRecurrence)),
          projectId: projectId,
          overrideFor: Value(overrideFor),
        ),
      );
      if (overrideFor != null) {
        await _updateExceptionForOverride(overrideFor, normalizeDate(date), projectId);
      }
      return id;
    });
  }

  Future<bool> updateTimeblock(Timeblock entry, [bool silent = false]) {
    return transaction(() async {
      if (entry.overrideFor != null) {
        await _updateExceptionForOverride(entry.overrideFor!, entry.date, entry.projectId);
      } else if (entry.recurrence != recurrenceNone) {
        entry = await _withOverrideExceptions(entry);
      }
      return _replaceTimeblock(entry, silent);
    });
  }

  /// Excludes the occurrence of the recurring timeblock [entry] on [date],
  /// so it is not shown on that day anymore.
  Future<bool> addExceptionDate(Timeblock entry, DateTime date) {
    return _replaceTimeblock(entry.copyWith(exceptionDates: _setExceptionDate(entry.exceptionDates, date, true)));
  }

  Future<bool> _replaceTimeblock(Timeblock entry, [bool silent = false]) {
    return update(timeblocks).replace(silent ? entry : entry.toCompanion(true).copyWith(lastChange: Value.absent()));
  }

  /// Returns [dates] with [date] added (if [isException] is true) or removed (if [isException] is false).
  static List<DateTime> _setExceptionDate(List<DateTime> dates, DateTime date, bool isException) {
    final day = normalizeDate(date);
    final withoutDay = dates.where((existing) => existing != day).toList();
    return isException ? [...withoutDay, day] : withoutDay;
  }

  /// An override with a different project than its recurring timeblock also excludes the recurring timeblock on its day.
  /// Adds or removes the [date] of an override in the exceptionDates of the recurring timeblock with [parentSyncIdHash] accordingly.
  Future<void> _updateExceptionForOverride(String parentSyncIdHash, DateTime date, int projectId) async {
    final parent = await getEntryBySyncIdHash(parentSyncIdHash);
    if (parent == null) {
      return;
    }
    final exceptionDates = _setExceptionDate(parent.exceptionDates, date, parent.projectId != projectId);
    if (!_sameDates(exceptionDates, parent.exceptionDates)) {
      await _replaceTimeblock(parent.copyWith(exceptionDates: exceptionDates));
    }
  }

  /// Returns the recurring timeblock [entry] with the days of all its overrides in its exceptionDates
  /// that have a different project than [entry] (see [_updateExceptionForOverride]).
  Future<Timeblock> _withOverrideExceptions(Timeblock entry) async {
    final overrides = await (select(timeblocks)..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash))).get();
    var exceptionDates = entry.exceptionDates;
    for (final override in overrides) {
      exceptionDates = _setExceptionDate(exceptionDates, override.date, override.projectId != entry.projectId);
    }
    return _sameDates(exceptionDates, entry.exceptionDates) ? entry : entry.copyWith(exceptionDates: exceptionDates);
  }

  static bool _sameDates(List<DateTime> a, List<DateTime> b) {
    return a.length == b.length && a.toSet().containsAll(b);
  }

  @override
  Future<int> deleteEntry(int id) {
    return transaction(() async {
      final entry = await getTimeblock(id);
      if (entry == null) {
        return 0;
      }

      final overrides = await (select(timeblocks)
        ..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash))).get();
      var count = 0;
      for (final override in overrides) {
        count += await super.deleteEntry(override.id);
      }
      return count + await super.deleteEntry(id);
    });
  }

  @override
  Future<Timeblock> getFromJson(Map<String, dynamic> map) async {
    await projectSyncIdHashToId(map);
    // Entries from older clients do not have exceptionDates
    map['exceptionDates'] ??= <String>[];
    return Timeblock.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Timeblock entry) async {
    final json = entry.toJson();
    await projectIdToSyncIdHash(json);
    return json;
  }

  @override
  UpdateCompanion<Timeblock> getCompanion(Timeblock entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Timeblock entry) {
    return entry.lastChange;
  }

  @override
  String getSyncIdHash(Timeblock entry) {
    return entry.syncIdHash;
  }

  @override
  TableInfo<SyncableTable, Timeblock> getTableInfo() {
    return timeblocks;
  }
}

extension TimeblockExceptions on Timeblock {
  /// Whether this (recurring) timeblock does not occur on the day of [date].
  bool isExceptionOn(DateTime date) => exceptionDates.contains(normalizeDate(date));
}
