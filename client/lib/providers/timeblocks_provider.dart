import 'package:drift/drift.dart' hide Column;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../constants.dart';
import '../database/database.dart';

final allTimeblocksProvider = StreamProvider<List<Timeblock>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.watchAllTimeblocks();
});

/// Checks if two DateTimes represent the same calendar day.
bool isSameCalendarDay(DateTime a, DateTime b) {
  return a.year == b.year && a.month == b.month && a.day == b.day;
}

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Determines whether a [Timeblock] occurs on a given [targetDate],
/// respecting recurrence rules ('daily', 'weekly', or non-repeating).
bool doesTimeblockOccurOnDay(Timeblock block, DateTime targetDate) {
  final blockStartDay = normalizeDate(block.date);
  final target = normalizeDate(targetDate);

  // Target date cannot be before the starting date of the timeblock
  if (target.isBefore(blockStartDay)) {
    return false;
  }

  final recurrence = block.recurrence?.toLowerCase();
  if (recurrence == recurrenceDaily) {
    return true;
  } else if (recurrence == recurrenceWeekly) {
    return target.weekday == blockStartDay.weekday;
  } else {
    // Non-repeating / 'none'
    return isSameCalendarDay(blockStartDay, target);
  }
}

/// Returns all timeblocks from [blocks] that occur on [targetDate],
/// sorted by their start time.
List<Timeblock> getTimeblocksForDay(List<Timeblock> blocks, DateTime targetDate) {
  final filtered = blocks
      .where((block) => doesTimeblockOccurOnDay(block, targetDate))
      .toList();

  filtered.sort((a, b) {
    final aHour = a.startTime.hour * 60 + a.startTime.minute;
    final bHour = b.startTime.hour * 60 + b.startTime.minute;
    return aHour.compareTo(bHour);
  });

  return filtered;
}

/// Controller / helper class for Timeblock database operations.
class TimeblocksNotifier {
  final AppDatabase db;

  TimeblocksNotifier(this.db);

  Future<int> addTimeblock({
    required String title,
    required DateTime date,
    required DateTime startTime,
    required DateTime endTime,
    String? recurrence,
    Color? color,
    int? projectId,
  }) async {
    return db.insertTimeblock(
      TimeblocksCompanion.insert(
        title: Value(title),
        date: normalizeDate(date),
        startTime: startTime,
        endTime: endTime,
        recurrence: Value(recurrence),
        color: Value(color),
        projectId: Value(projectId),
      ),
    );
  }

  Future<bool> updateTimeblock(Timeblock block) async {
    return db.updateTimeblock(block);
  }

  Future<int> deleteTimeblock(int id) async {
    return db.deleteTimeblock(id);
  }

  Future<bool> moveTimeblock({
    required Timeblock block,
    required DateTime newDate,
    required int newHour,
    int newMinute = 0,
  }) async {
    final duration = block.endTime.difference(block.startTime);
    final normalizedNewDate = normalizeDate(newDate);

    final newStartTime = DateTime(
      normalizedNewDate.year,
      normalizedNewDate.month,
      normalizedNewDate.day,
      newHour,
      newMinute,
    );
    final newEndTime = newStartTime.add(duration);

    final updated = block.copyWith(
      date: normalizedNewDate,
      startTime: newStartTime,
      endTime: newEndTime,
    );

    return db.updateTimeblock(updated);
  }
}

final timeblocksNotifierProvider = Provider<TimeblocksNotifier>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return TimeblocksNotifier(db);
});
