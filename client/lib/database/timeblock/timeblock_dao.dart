import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../../constants.dart';
import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'timeblock_dao.g.dart';

@DriftAccessor(tables: [Timeblocks, Projects], include: {'timeblock_sql.drift'})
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

  /// The timeblock that is active at [now], or null if there is none
  Future<Timeblock?> getActiveTimeblock(DateTime now) async {
    final day = normalizeDate(now);
    final blocks = await selectTimeblocksForDay(day).get();
    return findActiveTimeblock(filterOverriddenTimeblocks(blocks, day), now);
  }

  Future<Timeblock?> getTimeblock(int id) {
    return (select(timeblocks)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  /// If [entry] has no syncIdHash, it is only inserted if it does not exist yet (see [insertNewEntry]).
  /// There is only one override of a timeblock per day, so an existing one is replaced.
  Future<int> insertTimeblock(TimeblocksCompanion entry) async {
    final isTeam = await isTeamProject(entry.projectHashId.value);
    final overrideFor = entry.overrideFor.value;
    if (entry.syncIdHash.present && entry.syncIdHash.value.isNotEmpty) {
      return into(timeblocks).insert(entry.copyWith(isTeam: Value(isTeam)));
    }
    if (overrideFor == null) {
      return insertNewEntry(entry, isTeam: isTeam);
    }
    final syncIdHash = deriveSyncIdHash(overrideFor, formatDate(entry.date.value));
    entry = entry.copyWith(syncIdHash: Value(syncIdHash), isTeam: Value(isTeam));
    return transaction(() async {
      final existing = await getEntryBySyncIdHash(syncIdHash);
      if (existing == null) return into(timeblocks).insert(entry);
      await (update(timeblocks)..where((tbl) => tbl.id.equals(existing.id)))
          .write(entry.copyWith(userId: const Value.absent(), needsUpload: const Value(true)));
      return existing.id;
    });
  }

  /// [weekdays] (as [DateTime.weekday]) are the days a weekly timeblock occurs on (see [alignToWeekdays])
  Future<int> addTimeblock({
    required String? description,
    required DateTime date,
    required TimeOfDay startTime,
    required TimeOfDay endTime,
    required String recurrence,
    Set<int>? weekdays,
    DateTime? endRecurrence,
    required String projectHashId,
    String? overrideFor,
    bool hasFloatingNotification = false,
  }) {
    final aligned = alignToWeekdays(date, recurrence, weekdays);
    date = aligned.date;
    return transaction(() async {
      final id = await insertTimeblock(
        TimeblocksCompanion.insert(
          description: Value(description),
          date: normalizeDate(date),
          startTime: startTime,
          endTime: endTime,
          recurrence: recurrence,
          weekdays: Value(aligned.weekdays),
          endRecurrence: Value(endRecurrence == null ? null : normalizeDate(endRecurrence)),
          projectHashId: projectHashId,
          overrideFor: Value(overrideFor),
          hasFloatingNotification: Value(hasFloatingNotification),
        ),
      );
      if (overrideFor != null) {
        await _updateExceptionForOverride(overrideFor, normalizeDate(date), projectHashId);
      }
      return id;
    });
  }

  Future<bool> updateTimeblock(Timeblock entry, [bool silent = false]) {
    final aligned = alignToWeekdays(entry.date, entry.recurrence, parseWeekdays(entry.weekdays));
    entry = entry.copyWith(date: aligned.date, weekdays: Value(aligned.weekdays));
    return transaction(() async {
      if (!silent) {
        if (await _splitIfMovedWithPast(entry)) {
          return true;
        }
        await _deleteOverridesOnRemovedWeekdays(entry);
      }
      if (entry.overrideFor != null) {
        await _updateExceptionForOverride(entry.overrideFor!, entry.date, entry.projectHashId);
      } else if (entry.recurrence != recurrenceNone) {
        entry = await _withOverrideExceptions(entry);
      }
      return _replaceTimeblock(entry, silent);
    });
  }

  /// When a recurring timeblock whose first day is in the past and that still occurs after today is moved
  /// (its date, times, weekdays or kind of recurrence change), its past occurrences keep their times: The stored timeblock is kept but ends yesterday,
  /// and [entry] is added as a new timeblock, starting with its first occurrence from today on.
  /// Overrides and exception dates from today on are moved to the new timeblock.
  /// Returns false without changing anything if [entry] is not such a move, or if timeblocks can not be created
  /// in its project (see [ProjectDao.canCreateIn]).
  Future<bool> _splitIfMovedWithPast(Timeblock entry) async {
    final original = await getTimeblock(entry.id);
    if (original == null || original.recurrence == recurrenceNone || original.overrideFor != null) {
      return false;
    }
    final isMoved = original.date != entry.date || original.startTime != entry.startTime || original.endTime != entry.endTime
        || original.weekdays != entry.weekdays
        || (original.recurrence != entry.recurrence && entry.recurrence != recurrenceNone);
    final today = normalizeDate(clock.now());
    final yesterday = addDays(today, -1);
    if (!isMoved
        || original.date.isAfter(yesterday)
        || (original.endRecurrence != null && !original.endRecurrence!.isAfter(today))) {
      return false;
    }
    // The server would refuse the new timeblock and then accept the shortened original, which would only end the timeblock.
    // So without the permission to create timeblocks, the timeblock is moved as a whole.
    if (!await attachedDatabase.projectDao.canCreateIn(entry.projectHashId, timeblocksTable)) {
      return false;
    }

    final futureOverrides = await _endBefore(original, today);

    final newDate = _firstOccurrenceFrom(entry, today);
    if (entry.endRecurrence != null && newDate.isAfter(entry.endRecurrence!)) {
      // The moved timeblock does not occur from today on anymore
      return true;
    }
    final newId = await insertTimeblock(TimeblocksCompanion.insert(
      description: Value(entry.description),
      date: newDate,
      startTime: entry.startTime,
      endTime: entry.endTime,
      recurrence: entry.recurrence,
      weekdays: Value(entry.weekdays),
      endRecurrence: Value(entry.endRecurrence),
      projectHashId: entry.projectHashId,
      exceptionDates: Value(entry.exceptionDates.where((date) => !date.isBefore(newDate)).toList()),
      hasFloatingNotification: Value(entry.hasFloatingNotification),
    ));
    final newBlock = (await getTimeblock(newId))!;
    for (final override in futureOverrides) {
      if (!newBlock.includesWeekday(override.date.weekday)) {
        continue; // There is no occurrence left that it could replace
      }
      await insertTimeblock(override.toCompanion(false).copyWith(
        id: const Value.absent(),
        syncIdHash: const Value(''), // Makes sure the entry gets a new syncIdHash instead of reusing the syncId of the override
        overrideFor: Value(newBlock.syncIdHash),
        userId: const Value(null),
        lastChange: const Value.absent(),
        needsUpload: const Value(true),
      ));
    }
    final withExceptions = await _withOverrideExceptions(newBlock);
    if (withExceptions != newBlock) {
      await _replaceTimeblock(withExceptions);
    }
    return true;
  }

  /// Deletes the overrides of the weekly timeblock [entry] from today on that are on a weekday it does not occur on
  /// (anymore). Otherwise they would still be shown, without an occurrence they replace.
  Future<void> _deleteOverridesOnRemovedWeekdays(Timeblock entry) async {
    if (entry.recurrence != recurrenceWeekly) {
      return;
    }
    for (final override in await _overridesFrom(entry, normalizeDate(clock.now()))) {
      if (!entry.includesWeekday(override.date.weekday)) {
        await super.deleteEntry(override.id);
      }
    }
  }

  /// The overrides of [entry] on [day] or later
  Future<List<Timeblock>> _overridesFrom(Timeblock entry, DateTime day) {
    return (select(timeblocks)
      ..where((tbl) => tbl.overrideFor.equals(entry.syncIdHash) & tbl.date.isBiggerOrEqualValue(const DateConverter().toSql(day))))
        .get();
  }

  /// Lets the recurring timeblock [original] end on the day before [today]. Its exception dates from [today] on are
  /// removed and its overrides from [today] on are deleted. Returns the deleted overrides.
  Future<List<Timeblock>> _endBefore(Timeblock original, DateTime today) async {
    await _replaceTimeblock(original.copyWith(
      endRecurrence: Value(addDays(today, -1)),
      exceptionDates: original.exceptionDates.where((date) => date.isBefore(today)).toList(),
    ));

    final futureOverrides = await _overridesFrom(original, today);
    for (final override in futureOverrides) {
      await super.deleteEntry(override.id);
    }
    return futureOverrides;
  }

  /// Deletes the timeblock [id] with its overrides (see [deleteEntry]).
  /// A recurring timeblock whose first day is in the past and that still occurs today or later is not deleted,
  /// so its past occurrences are kept: It ends yesterday instead (see [_endBefore]).
  Future<void> deleteTimeblock(int id) {
    return transaction(() async {
      final entry = await getTimeblock(id);
      if (entry == null) {
        return;
      }
      final today = normalizeDate(clock.now());
      final hasPastAndFuture = entry.recurrence != recurrenceNone
          && entry.overrideFor == null
          && entry.date.isBefore(today)
          && (entry.endRecurrence == null || !entry.endRecurrence!.isBefore(today));
      if (hasPastAndFuture) {
        await _endBefore(entry, today);
      } else {
        await deleteEntry(id);
      }
    });
  }

  /// The first day from [from] on on which [block] occurs (see [TimeblockOccurrences.occursOn]), ignoring its
  /// endRecurrence. Timeblocks without recurrence keep their date.
  static DateTime _firstOccurrenceFrom(Timeblock block, DateTime from) {
    final date = normalizeDate(block.date);
    from = normalizeDate(from);
    if (!date.isBefore(from)) {
      return date;
    }
    switch (block.recurrence) {
      case recurrenceDaily:
        return from;
      case recurrenceWeekly:
        return _firstWeekdayFrom(from, block.includesWeekday);
      case recurrenceMonthly:
        // Months without the day of [date] are skipped
        for (var month = from.month; ; month++) {
          final candidate = DateTime(from.year, month, date.day);
          if (candidate.day == date.day && !candidate.isBefore(from)) {
            return candidate;
          }
        }
      default:
        return date;
    }
  }

  static DateTime _firstWeekdayFrom(DateTime from, bool Function(int weekday) matches) {
    for (var offset = 0; offset < weekLength; offset++) {
      final day = addDays(from, offset);
      if (matches(day.weekday)) return day;
    }
    return from;
  }

  /// The date and [Timeblock.weekdays] to store for a timeblock starting on [date] that occurs on [weekdays] (as
  /// [DateTime.weekday]). The date is moved to the first of the weekdays. Weekdays are only stored for weekly
  /// timeblocks with several of them, since a single one is always the weekday of the date.
  static ({DateTime date, String? weekdays}) alignToWeekdays(DateTime date, String recurrence, Set<int>? weekdays) {
    date = normalizeDate(date);
    if (recurrence != recurrenceWeekly || weekdays == null || weekdays.isEmpty) {
      return (date: date, weekdays: null);
    }
    return (
      date: _firstWeekdayFrom(date, weekdays.contains),
      weekdays: weekdays.length == 1 ? null : formatWeekdays(weekdays),
    );
  }

  /// Excludes the occurrence of the recurring timeblock [entry] on [date],
  /// so it is not shown on that day anymore.
  Future<bool> addExceptionDate(Timeblock entry, DateTime date) {
    return _replaceTimeblock(entry.copyWith(exceptionDates: _setExceptionDate(entry.exceptionDates, date, true)));
  }

  Future<bool> _replaceTimeblock(Timeblock entry, [bool silent = false]) async {
    entry = entry.copyWith(isTeam: await isTeamProject(entry.projectHashId));
    return update(timeblocks).replace(silent ? entry : entry.toCompanion(false).copyWith(lastChange: Value.absent(), needsUpload: const Value(true)));
  }

  /// Returns [dates] with [date] added (if [isException] is true) or removed (if [isException] is false).
  static List<DateTime> _setExceptionDate(List<DateTime> dates, DateTime date, bool isException) {
    final day = normalizeDate(date);
    final withoutDay = dates.where((existing) => existing != day).toList();
    return isException ? [...withoutDay, day] : withoutDay;
  }

  /// An override with a different project than its recurring timeblock also excludes the recurring timeblock on its day.
  /// Adds or removes the [date] of an override in the exceptionDates of the recurring timeblock with [parentSyncIdHash] accordingly.
  Future<void> _updateExceptionForOverride(String parentSyncIdHash, DateTime date, String projectHashId) async {
    final parent = await getEntryBySyncIdHash(parentSyncIdHash);
    if (parent == null) {
      return;
    }
    final exceptionDates = _setExceptionDate(parent.exceptionDates, date, parent.projectHashId != projectHashId);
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
      exceptionDates = _setExceptionDate(exceptionDates, override.date, override.projectHashId != entry.projectHashId);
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
    // Entries from older clients do not have exceptionDates
    map['exceptionDates'] ??= <String>[];
    // Entries from older clients and timeblocks created via CalDav do not have hasFloatingNotification
    map['hasFloatingNotification'] ??= false;
    return Timeblock.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Timeblock entry) async {
    return entry.toJson();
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

/// Reads [Timeblock.weekdays] as a set of [DateTime.weekday]
Set<int>? parseWeekdays(String? weekdays) {
  if (weekdays == null) return null;
  final codes = weekdays.split(',');
  return {
    for (final (index, code) in weekdayCodes.indexed)
      if (codes.contains(code)) index + 1,
  };
}

/// The opposite of [parseWeekdays]
String formatWeekdays(Set<int> weekdays) => [
  for (final (index, code) in weekdayCodes.indexed)
    if (weekdays.contains(index + 1)) code,
].join(',');

extension TimeblockOccurrences on Timeblock {
  /// Whether this (recurring) timeblock does not occur on the day of [date].
  bool isExceptionOn(DateTime date) => exceptionDates.contains(normalizeDate(date));

  /// Whether this timeblock can occur on [weekday] (as [DateTime.weekday]). Always true if it is not weekly.
  bool includesWeekday(int weekday) =>
      recurrence != recurrenceWeekly || (weekdays?.contains(weekdayCodes[weekday - 1]) ?? date.weekday == weekday);

  /// Whether this timeblock is selected by selectTimeblocksForDay for [day] (at the start of the day).
  /// Exceptions and overrides are not considered (see [filterOverriddenTimeblocks]).
  bool occursOn(DateTime day) {
    if (date == day && weekdays == null) return true;
    if (date.isAfter(day) || (endRecurrence?.isBefore(day) ?? false)) return false;
    return switch (recurrence) {
      recurrenceDaily => true,
      recurrenceWeekly => includesWeekday(day.weekday),
      // Like in iCalendar, months without the day of the date (e.g. the 31st) are skipped
      recurrenceMonthly => date.day == day.day,
      _ => false,
    };
  }

  /// This timeblock after its occurrence on the day [from] was moved to the day [to].
  /// If it occurs on several weekdays, only the weekday of the occurrence is replaced, all others are kept.
  Timeblock withMovedOccurrence(DateTime from, DateTime to) {
    to = normalizeDate(to);
    final days = parseWeekdays(weekdays);
    if (days == null) {
      return copyWith(date: to);
    }
    days
      ..remove(from.weekday)
      ..add(to.weekday);
    return copyWith(date: to.isBefore(date) ? to : date, weekdays: Value(formatWeekdays(days)));
  }
}

/// The timeblocks of [blocks] (all timeblocks) on each of the [dayCount] days from [firstDay] on, ordered by their start
/// time and without the ones that are overridden or excluded (see [filterOverriddenTimeblocks]).
/// The same as selectTimeblocksForDay for every day, but without a query for each of them.
Map<DateTime, List<Timeblock>> timeblocksByDay(List<Timeblock> blocks, DateTime firstDay, int dayCount) {
  final sorted = [...blocks]..sort((a, b) {
    final order = a.startTime.compareTo(b.startTime);
    return order != 0 ? order : a.id.compareTo(b.id);
  });
  return {
    for (var offset = 0; offset < dayCount; offset++)
      if (addDays(firstDay, offset) case final day)
        day: filterOverriddenTimeblocks(sorted.where((block) => block.occursOn(day)).toList(), day),
  };
}

/// Filters a list of timeblocks of [day], removing timeblocks that have [day] in their exceptionDates,
/// and recurring timeblocks that have an override whose `overrideFor` matches their syncIdHash.
List<Timeblock> filterOverriddenTimeblocks(List<Timeblock> blocks, DateTime day) {
  final overrides = {
    for (final block in blocks)
      if (block.overrideFor != null) block.overrideFor!,
  };
  return blocks.where((block) => !overrides.contains(block.syncIdHash) && !block.isExceptionOn(day)).toList();
}

/// Returns the first of [blocks] (of the day of [currentTime]) whose time range contains the time of [currentTime].
Timeblock? findActiveTimeblock(List<Timeblock> blocks, DateTime currentTime) {
  final currentMinutes = currentTime.hour * 60 + currentTime.minute;
  for (final block in blocks) {
    final start = block.startTime.hour * 60 + block.startTime.minute;
    final end = block.endTime.hour * 60 + block.endTime.minute;
    if (currentMinutes >= start && currentMinutes < end) {
      return block;
    }
  }
  return null;
}


/// The first time after [after] at which one of [blocks] (of [day]) starts or ends, or null if there is none.
DateTime? nextTimeblockChange(List<Timeblock> blocks, DateTime day, DateTime after) {
  DateTime? next;
  for (final block in blocks) {
    final startDate = combineDateAndTime(day, block.startTime);
    final endDate = combineDateAndTime(day, block.endTime);
    for (final current in [startDate, endDate]) {
      if (current.isAfter(after) && (next == null || current.isBefore(next))) {
        next = current;
      }
    }
  }
  return next;
}
