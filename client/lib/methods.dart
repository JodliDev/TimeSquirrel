import 'dart:convert';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'l10n/gen_l10n/app_localizations.dart';

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Returns the latest possible time on the day of [date] (23:59), as timeblocks may not span over midnight.
DateTime endOfDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59);
}

/// Returns [date] normalized and moved by [days] days. Unlike [DateTime.add], this is safe across daylight saving changes.
DateTime addDays(DateTime date, int days) {
  return DateTime(date.year, date.month, date.day + days);
}

/// Returns the Monday of the week of [date].
DateTime startOfWeek(DateTime date) {
  return addDays(date, 1 - date.weekday);
}

/// Returns the ISO 8601 calendar week of [date].
int isoWeekNumber(DateTime date) {
  // The week belongs to the year of its Thursday
  final thursday = addDays(date, DateTime.thursday - date.weekday);
  final firstThursday = addDays(DateTime(thursday.year, 1, 4), DateTime.thursday - DateTime(thursday.year, 1, 4).weekday);
  return 1 + (thursday.difference(firstThursday).inHours / (24 * 7)).round();
}

/// Formats [duration] as hours and minutes, e.g. "3:05" or "-0:45".
String formatHoursMinutes(Duration duration) {
  final sign = duration.isNegative ? '-' : '';
  final absolute = duration.abs();
  return '$sign${absolute.inHours}:${(absolute.inMinutes % 60).toString().padLeft(2, '0')}';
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

/// Derives a deterministic syncIdHash from [parentSyncIdHash] and [key],
/// so entries derived from the same parent on different devices end up with the same syncIdHash.
String deriveSyncIdHash(String parentSyncIdHash, String key) {
  return sha256.convert(utf8.encode('$parentSyncIdHash|$key')).toString();
}

AppLocalizations getAppLocalizations([Locale? locale]) {
  final targetLocale = locale ?? PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(targetLocale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}