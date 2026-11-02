import 'dart:convert';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:time_squirrel_client/constants.dart';

import 'l10n/gen_l10n/app_localizations.dart';

/// Removes whitespace and trailing slashes from the URL of a sync server.
String normalizeServerUrl(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Returns the latest possible time on the day of [date] (23:59:59).
DateTime endOfDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59, 59);
}

/// The latest time of a day that can be stored. Entries ending at midnight end at this time.
const lastTimeOfDay = TimeOfDay(hour: 23, minute: 59);

/// Combines the day of [date] with [time].
DateTime combineDateAndTime(DateTime date, TimeOfDay time) {
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Returns [date] normalized and moved by [days] days. Unlike [DateTime.add], this is safe across daylight saving changes.
DateTime addDays(DateTime date, int days) {
  return DateTime(date.year, date.month, date.day + days);
}

int _firstDayOfWeek = 1;
int getFirstDayOfWeekIndex() => _firstDayOfWeek;
int setFirstDayOfWeekIndex(int firstDayOfWeek) => _firstDayOfWeek = firstDayOfWeek; //TODO: Add setting to let the user change the firstDayOfWeek

/// Returns the first day of the week of [date].
DateTime startOfWeek(DateTime date) {
  //The inner modulo is needed because Sunday can be 7 in DateTime.weekday or 0 in MaterialLocalizations.firstDayOfWeekIndex
  return addDays(date, (weekLength - (_firstDayOfWeek - date.weekday) % weekLength) % weekLength * -1);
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
  return '$sign${absolute.inHours.toString().padLeft(2, '0')}:${(absolute.inMinutes % 60).toString().padLeft(2, '0')}';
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

String formatHours(AppLocalizations l10n, Duration duration) => l10n.hoursShort(formatHoursMinutes(duration));

String formatSignedHours(AppLocalizations l10n, Duration duration) =>
    '${duration > Duration.zero ? '+' : ''}${formatHours(l10n, duration)}';

String formatPercent(double? value) => value == null ? '–' : '${(value * 100).round()} %';