import 'dart:convert';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'constants.dart';
import 'database/database.dart';
import 'l10n/gen_l10n/app_localizations.dart';

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Filters a list of timeblocks for a given [date], removing timeblocks with
/// [overrideDeletion] set to true, non-applicable timeblocks for that date,
/// and recurring timeblocks that have an override whose `overrideFor` matches
/// their [syncIdHash] on [date].
List<Timeblock> filterTimeblocksForDay(List<Timeblock> blocks, DateTime date) {
  final targetDate = normalizeDate(date);
  final overriddenHashes = <String>{};

  for (final block in blocks) {
    if (block.overrideFor != null &&
        block.overrideFor!.isNotEmpty &&
        normalizeDate(block.date) == targetDate) {
      overriddenHashes.add(block.overrideFor!);
    }
  }

  return blocks.where((block) {
    if (block.overrideDeletion == true) {
      return false;
    }
    if (overriddenHashes.contains(block.syncIdHash)) {
      return false;
    }

    final blockDate = normalizeDate(block.date);
    final recurrence = block.recurrence.toLowerCase();

    switch (recurrence) {
      case recurrenceDaily:
        return !blockDate.isAfter(targetDate);
      case recurrenceWeekly:
        return !blockDate.isAfter(targetDate) && block.date.weekday == targetDate.weekday;
      default:
        return blockDate == targetDate;
    }
  }).toList();
}

/// Returns the latest possible time on the day of [date] (23:59), as timeblocks may not span over midnight.
DateTime endOfDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59);
}

/// Clamps [start] and [end] to a single day so they do not span over midnight.
/// By default the day of [start] is kept and [end] is clamped. If [keepEndDay] is true,
/// the day of [end] is kept and [start] is clamped instead.
({DateTime start, DateTime end}) clampToSingleDay(DateTime start, DateTime end, {bool keepEndDay = false}) {
  if (keepEndDay) {
    final dayStart = normalizeDate(end);
    return (start: start.isBefore(dayStart) ? dayStart : start, end: end);
  }
  final dayEnd = endOfDay(start);
  return (start: start, end: end.isAfter(dayEnd) ? dayEnd : end);
}

String calculateSyncIdHash<T>(UpdateCompanion<T> entry) {
  return sha256.convert(utf8.encode(entry.toString())).toString();
}

AppLocalizations getAppLocalizations([Locale? locale]) {
  final targetLocale = locale ?? PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(targetLocale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}