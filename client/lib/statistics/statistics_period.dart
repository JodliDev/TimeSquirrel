import 'package:material_ui/material_ui.dart' show DateTimeRange;
import 'package:intl/intl.dart';

import '../constants.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';

enum PeriodType { week, month, year, custom }

/// A part of a [StatisticsPeriod], e.g. a single day of a week, used as a bar or column.
class StatBucket {
  final DateTime from;
  final DateTime to;
  final String label;

  const StatBucket(this.from, this.to, this.label);
}

/// The range of days statistics are shown for, from [from] (inclusive) to [to] (exclusive).
class StatisticsPeriod {
  final PeriodType type;
  final DateTime from;
  final DateTime to;

  const StatisticsPeriod._(this.type, this.from, this.to);

  /// The week, month or year containing [date]. Weeks start with [firstDayOfWeek] (as [DateTime.weekday]).
  factory StatisticsPeriod.containing(PeriodType type, DateTime date, int firstDayOfWeek) {
    switch (type) {
      case PeriodType.week:
        final start = startOfWeek(date, firstDayOfWeek);
        return StatisticsPeriod._(type, start, addDays(start, 7));
      case PeriodType.month:
        return StatisticsPeriod._(type, DateTime(date.year, date.month), DateTime(date.year, date.month + 1));
      case PeriodType.year:
        return StatisticsPeriod._(type, DateTime(date.year), DateTime(date.year + 1));
      case PeriodType.custom:
        final start = startOfWeek(date, firstDayOfWeek);
        return StatisticsPeriod.custom(DateTimeRange(start: start, end: addDays(start, 6)));
    }
  }

  /// This period for weeks starting with [firstDayOfWeek] (as [DateTime.weekday]).
  /// A week period moves to the week that shares the most days with it, other periods are not affected.
  StatisticsPeriod withFirstDayOfWeek(int firstDayOfWeek) =>
      type == PeriodType.week ? StatisticsPeriod.containing(type, addDays(from, weekLength ~/ 2), firstDayOfWeek) : this;

  /// A custom period including the first and last day of [range].
  factory StatisticsPeriod.custom(DateTimeRange range) {
    return StatisticsPeriod._(PeriodType.custom, normalizeDate(range.start), addDays(range.end, 1));
  }

  // Computed in UTC so daylight saving changes do not affect the result
  int get dayCount => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  /// The last day included in the period.
  DateTime get lastDay => addDays(to, -1);

  DateTimeRange get dateRange => DateTimeRange(start: from, end: lastDay);

  bool contains(DateTime date) => !date.isBefore(from) && date.isBefore(to);

  /// The previous period for a negative [direction], the next one for a positive one.
  StatisticsPeriod shift(int direction) {
    switch (type) {
      case PeriodType.week:
        return StatisticsPeriod._(type, addDays(from, 7 * direction), addDays(to, 7 * direction));
      case PeriodType.month:
        return StatisticsPeriod._(type, DateTime(from.year, from.month + direction), DateTime(from.year, from.month + direction + 1));
      case PeriodType.year:
        return StatisticsPeriod._(type, DateTime(from.year + direction), DateTime(from.year + direction + 1));
      case PeriodType.custom:
        return StatisticsPeriod._(type, addDays(from, dayCount * direction), addDays(to, dayCount * direction));
    }
  }

  String label() {
    switch (type) {
      case PeriodType.month:
        return DateFormat.yMMMM().format(from);
      case PeriodType.year:
        return DateFormat.y().format(from);
      case PeriodType.week:
      case PeriodType.custom:
        return '${DateFormat.MMMd().format(from)} – ${DateFormat.yMMMd().format(lastDay)}';
    }
  }

  /// Buckets for charts over time: days, or months for long periods.
  List<StatBucket> chartBuckets() {
    switch (type) {
      case PeriodType.week:
        return _dayBuckets(DateFormat.E());
      case PeriodType.month:
        return _dayBuckets(DateFormat.d());
      case PeriodType.year:
        return _monthBuckets();
      case PeriodType.custom:
        return dayCount <= 62 ? _dayBuckets(DateFormat.Md()) : _monthBuckets();
    }
  }

  /// Buckets for the columns of the timesheet: days of a week, calendar weeks of a month or months of a year.
  /// Calendar weeks start with [firstDayOfWeek] (as [DateTime.weekday]).
  List<StatBucket> timesheetBuckets(AppLocalizations l10n, int firstDayOfWeek) {
    switch (type) {
      case PeriodType.week:
        return _dayBuckets(DateFormat.E());
      case PeriodType.month:
        return _weekBuckets(l10n, firstDayOfWeek);
      case PeriodType.year:
        return _monthBuckets();
      case PeriodType.custom:
        if (dayCount <= 14) return _dayBuckets(DateFormat.Md());
        return dayCount <= 92 ? _weekBuckets(l10n, firstDayOfWeek) : _monthBuckets();
    }
  }

  List<StatBucket> _dayBuckets(DateFormat format) {
    return [
      for (var day = from; day.isBefore(to); day = addDays(day, 1))
        StatBucket(day, addDays(day, 1), format.format(day)),
    ];
  }

  List<StatBucket> _weekBuckets(AppLocalizations l10n, int firstDayOfWeek) {
    return [
      for (var week = startOfWeek(from, firstDayOfWeek); week.isBefore(to); week = addDays(week, 7))
        StatBucket(
          week.isBefore(from) ? from : week,
          addDays(week, 7).isAfter(to) ? to : addDays(week, 7),
          // The middle day, so weeks not starting on Monday get the ISO week most of their days belong to
          l10n.calendarWeekShort(isoWeekNumber(addDays(week, 3))),
        ),
    ];
  }

  List<StatBucket> _monthBuckets() {
    final format = type == PeriodType.year ? DateFormat.MMM() : DateFormat.yMMM();
    return [
      for (var month = DateTime(from.year, from.month); month.isBefore(to); month = DateTime(month.year, month.month + 1))
        StatBucket(
          month.isBefore(from) ? from : month,
          DateTime(month.year, month.month + 1).isAfter(to) ? to : DateTime(month.year, month.month + 1),
          format.format(month),
        ),
    ];
  }

  @override
  bool operator ==(Object other) => other is StatisticsPeriod && other.type == type && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(type, from, to);
}
