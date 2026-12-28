import 'dart:convert';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show BuildContext, MaterialLocalizations, TimeOfDay;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'l10n/gen_l10n/app_localizations.dart';

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

/// Returns the latest possible time on the day of [date] (23:59:59).
DateTime endOfDay(DateTime date) {
  return DateTime(date.year, date.month, date.day, 23, 59, 59);
}

/// The latest time of a day that can be stored for a recording. Recordings ending at midnight end at this time.
const lastWallTime = WallTime(hour: 23, minute: 59, second: 59);

/// Combines the day of [date] with [time].
DateTime combineDateAndTime(DateTime date, TimeOfDay time) {
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Returns [date] normalized and moved by [days] days. Unlike [DateTime.add], this is safe across daylight saving changes.
DateTime addDays(DateTime date, int days) {
  return DateTime(date.year, date.month, date.day + days);
}

/// The first day of the week, as [DateTime.weekday] (e.g. [DateTime.monday]).
/// This is the one the user chose in the settings, or the one of the locale of [context].
/// Unlike [MaterialLocalizations.firstDayOfWeekIndex], Sunday is 7.
int firstDayOfWeekOf(BuildContext context) {
  final index = MaterialLocalizations.of(context).firstDayOfWeekIndex;
  return index == 0 ? DateTime.sunday : index;
}

/// Returns the first day of the week of [date], for weeks starting with [firstDayOfWeek] (as [DateTime.weekday]).
DateTime startOfWeek(DateTime date, int firstDayOfWeek) {
  //The inner modulo is needed because Sunday can be 7 in DateTime.weekday or 0 in MaterialLocalizations.firstDayOfWeekIndex
  return addDays(date, (weekLength - (firstDayOfWeek - date.weekday) % weekLength) % weekLength * -1);
}

/// Returns the ISO 8601 calendar week of [date].
int isoWeekNumber(DateTime date) {
  // The week belongs to the year of its Thursday
  final thursday = addDays(date, DateTime.thursday - date.weekday);
  final firstThursday = addDays(DateTime(thursday.year, 1, 4), DateTime.thursday - DateTime(thursday.year, 1, 4).weekday);
  return 1 + (thursday.difference(firstThursday).inHours / (24 * 7)).round();
}


String setDigits(int value, [int digits = 2]) {
  return value.toString().padLeft(digits, '0');
}

String formatDate(DateTime value) {
  return '${setDigits(value.year, 4)}-${setDigits(value.month)}-${setDigits(value.day)}';
}
String format24hTime(TimeOfDay value) {
  return '${setDigits(value.hour)}:${setDigits(value.minute)}';
}
String format24hTimeWithSeconds(WallTime value) {
  return '${setDigits(value.hour)}:${setDigits(value.minute)}:${setDigits(value.second)}';
}
/// Formats [duration] as hours and minutes, e.g. "3:05" or "-0:45".
String formatDuration(Duration duration, [bool showSeconds = false]) {
  final sign = duration.isNegative ? '-' : '';
  final absolute = duration.abs();
  return showSeconds
    ? '$sign${setDigits(absolute.inHours)}:${setDigits(absolute.inMinutes % 60)}:${setDigits(absolute.inSeconds % 60)}'
    : '$sign${setDigits(absolute.inHours)}:${setDigits(absolute.inMinutes % 60)}';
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

String hashSecret(String value) {
  return sha256.convert(utf8.encode(value)).toString();
}

/// Creates a SHA256 hash from the json of an object.
/// We use SHA256 because it is widely known on other platforms so we can implement it on the server as well.
/// We use jsonEncode instead of the provided toString() function in drift for the same reason.
/// Entries with the same content are meant to produce the same hash so adding the same entry on
/// different clients would not create duplicates
String calculateSyncIdHash<T>(UpdateCompanion<T> entry) {
  return hashSecret(entry.toString());
}

/// Derives a deterministic syncIdHash from [parentSyncIdHash] and [key],
/// so entries derived from the same parent on different devices end up with the same syncIdHash.
String deriveSyncIdHash(String parentSyncIdHash, String key) {
  return hashSecret('$parentSyncIdHash|$key');
}

AppLocalizations getAppLocalizations([Locale? locale]) {
  final targetLocale = locale ?? PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(targetLocale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}

String formatHours(AppLocalizations l10n, Duration duration) => l10n.hoursShort(formatDuration(duration));

String formatSignedHours(AppLocalizations l10n, Duration duration) =>
    '${duration > Duration.zero ? '+' : ''}${formatHours(l10n, duration)}';

String formatPercent(double? value) => value == null ? '–' : '${(value * 100).round()} %';

/// Formats a whole [amount] of money with the currency [symbol], e.g. "€1,250".
String formatAmount(int amount, String symbol) => NumberFormat.currency(symbol: symbol, decimalDigits: 0).format(amount).trim();

/// Formats an hourly rate, rounded to a whole amount. Null is shown as "–".
String formatRate(double? rate, String symbol) => rate == null ? '–' : formatAmount(rate.round(), symbol);
/// Message of [error] without the `Exception: ` prefix, to be shown to the user
String errorMessage(Object error) => error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '');
