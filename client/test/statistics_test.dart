import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations_en.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/statistics/statistics.dart';
import 'package:time_squirrel_client/statistics/statistics_period.dart';

Timeblock _block({
  required int id,
  required String projectHashId,
  required DateTime date,
  required int startHour,
  required int endHour,
  String recurrence = recurrenceNone,
  DateTime? endRecurrence,
  String? overrideFor,
  List<DateTime> exceptionDates = const [],
}) {
  return Timeblock(
    id: id,
    lastChange: DateTime(2026),
    syncIdHash: 'block$id',
    isTeam: false,
    needsUpload: false,
    description: '',
    date: date,
    startTime: TimeOfDay.fromDateTime(DateTime(date.year, date.month, date.day, startHour)),
    endTime: TimeOfDay.fromDateTime(DateTime(date.year, date.month, date.day, endHour)),
    recurrence: recurrence,
    endRecurrence: endRecurrence,
    projectHashId: projectHashId,
    overrideFor: overrideFor,
    exceptionDates: exceptionDates,
    hasFloatingNotification: false,
  );
}

Recording _recording(int id, String projectHashId, DateTime start, DateTime? end, {List<RecordingBreak> breaks = const []}) {
  return Recording(
    id: id,
    lastChange: DateTime(2026),
    syncIdHash: 'recording$id',
    isTeam: false,
    needsUpload: false,
    projectHashId: projectHashId,
    date: normalizeDate(start),
    startTime: WallTime.fromDateTime(start),
    endTime: end == null ? null : WallTime.fromDateTime(end),
    paymentType: paymentTypeNone,
    breaks: breaks,
  );
}

void main() {
  group('Statistics.compute', () {
    final monday = DateTime(2026, 10, 19);
    final timeblocks = [
      // Project 1: 9:00 - 11:00 daily from Monday to Wednesday, deleted on Tuesday -> 4h planned
      _block(id: 1, projectHashId: 'p1', date: monday, startHour: 9, endHour: 11, recurrence: recurrenceDaily, endRecurrence: DateTime(2026, 10, 21), exceptionDates: [DateTime(2026, 10, 20)]),
      // Project 2: Thursday 14:00 - 15:00 -> 1h planned
      _block(id: 3, projectHashId: 'p2', date: DateTime(2026, 10, 22), startHour: 14, endHour: 15),
    ];
    final recordings = [
      // 2.5h, 1.5h of them within the timeblock
      _recording(1, 'p1', DateTime(2026, 10, 19, 9, 30), DateTime(2026, 10, 19, 12)),
      // 1h, 0.5h of them within the timeblock
      _recording(2, 'p2', DateTime(2026, 10, 22, 13, 30), DateTime(2026, 10, 22, 14, 30)),
      // Still running, 2h until now
      _recording(3, 'p1', DateTime(2026, 10, 23, 8), null),
      // Outside of the range
      _recording(4, 'p1', DateTime(2026, 10, 26, 8), DateTime(2026, 10, 26, 9)),
    ];
    final now = DateTime(2026, 10, 23, 10);

    Statistics compute([String? projectHashId]) => Statistics.compute(
      recordings: recordings,
      timeblocks: timeblocks,
      from: monday,
      to: DateTime(2026, 10, 26),
      now: now,
      projectHashId: projectHashId,
    );

    test('computes recorded, planned, matched and unplanned totals', () {
      final total = compute().total;
      expect(total.recorded, const Duration(hours: 5, minutes: 30));
      expect(total.planned, const Duration(hours: 5));
      expect(total.matched, const Duration(hours: 2));
      expect(total.unplanned, const Duration(hours: 3, minutes: 30));
      expect(total.difference, const Duration(minutes: 30));
      expect(total.adherence, closeTo(0.4, 0.001));
      expect(total.unplannedShare, closeTo(3.5 / 5.5, 0.001));
    });

    test('groups times per project and day', () {
      final stats = compute();
      expect(stats.byProject['p1']!.recorded, const Duration(hours: 4, minutes: 30));
      expect(stats.byProject['p1']!.planned, const Duration(hours: 4));
      expect(stats.byProject['p2']!.matched, const Duration(minutes: 30));
      expect(stats.recordedPerDay[DateTime(2026, 10, 23)], const Duration(hours: 2));
      expect(stats.totalBetween(DateTime(2026, 10, 22), DateTime(2026, 10, 23)).recorded, const Duration(hours: 1));
      expect(stats.lastRecordedDay('p1'), DateTime(2026, 10, 23));
      expect(stats.lastRecordedDay('p3'), isNull);
    });

    test('computes session statistics', () {
      final stats = compute();
      expect(stats.sessions.length, 3);
      expect(stats.longestSession, const Duration(hours: 2, minutes: 30));
      expect(stats.averageSession, const Duration(minutes: 110));
      expect(stats.trackedDayCount, 3);
      expect(stats.averagePerTrackedDay, const Duration(minutes: 110));
    });

    test('filters by project', () {
      final total = compute('p2').total;
      expect(total.recorded, const Duration(hours: 1));
      expect(total.planned, const Duration(hours: 1));
      expect(total.unplanned, const Duration(minutes: 30));
    });

    test('does not count overlapping timeblocks twice', () {
      final stats = Statistics.compute(
        recordings: const [],
        timeblocks: [
          _block(id: 1, projectHashId: 'p1', date: monday, startHour: 9, endHour: 11),
          _block(id: 2, projectHashId: 'p1', date: monday, startHour: 10, endHour: 12),
        ],
        from: monday,
        to: addDays(monday, 1),
        now: now,
      );
      expect(stats.total.planned, const Duration(hours: 3));
    });

    test('does not include timeblocks in the future', () {
      Statistics computeAt(DateTime now) => Statistics.compute(
        recordings: [_recording(1, 'p1', DateTime(2026, 10, 19, 9), DateTime(2026, 10, 19, 10))],
        timeblocks: [
          // 9:00 - 11:00 every day
          _block(id: 1, projectHashId: 'p1', date: monday, startHour: 9, endHour: 11, recurrence: recurrenceDaily),
          _block(id: 2, projectHashId: 'p2', date: DateTime(2026, 10, 20), startHour: 14, endHour: 15),
        ],
        from: monday,
        to: addDays(monday, 7),
        now: now,
      );

      // Between the timeblocks of Tuesday
      final stats = computeAt(DateTime(2026, 10, 20, 12));
      expect(stats.total.planned, const Duration(hours: 4));
      expect(stats.byProject.keys, ['p1']);
      expect(stats.days.keys, unorderedEquals([monday, DateTime(2026, 10, 20)]));
      expect(stats.flows, {('p1', 'p1'): const Duration(hours: 1), ('p1', null): const Duration(hours: 3)});

      // An active timeblock counts until now
      expect(computeAt(DateTime(2026, 10, 20, 9, 30)).total.planned, const Duration(hours: 2, minutes: 30));
      expect(computeAt(DateTime(2026, 10, 20, 9)).total.planned, const Duration(hours: 2));
      // The whole period is in the past or in the future
      expect(computeAt(DateTime(2026, 11)).total.planned, const Duration(hours: 15));
      expect(computeAt(DateTime(2026, 10, 18)).total.planned, Duration.zero);
    });

    test('computes flows from planned to recorded time', () {
      final stats = compute();
      expect(stats.flows, {
        ('p1', 'p1'): const Duration(hours: 1, minutes: 30),
        ('p1', null): const Duration(hours: 2, minutes: 30),
        (null, 'p1'): const Duration(hours: 3),
        ('p2', 'p2'): const Duration(minutes: 30),
        ('p2', null): const Duration(minutes: 30),
        (null, 'p2'): const Duration(minutes: 30),
      });
      final total = stats.total;
      Duration sum(bool Function(FlowKey key) test) =>
          stats.flows.entries.where((e) => test(e.key)).fold(Duration.zero, (a, e) => a + e.value);
      expect(sum((key) => key.$1 != null && key.$1 == key.$2), total.matched);
      expect(sum((key) => key.$1 == null), total.unplanned);
      expect(sum((key) => key.$1 != null), total.planned);
      expect(sum((key) => key.$2 != null), total.recorded);
    });

    test('computes flows between different projects', () {
      final stats = Statistics.compute(
        recordings: [
          _recording(1, 'p2', DateTime(2026, 10, 19, 9), DateTime(2026, 10, 19, 10)),
          _recording(2, 'p1', DateTime(2026, 10, 19, 10), DateTime(2026, 10, 19, 12)),
        ],
        timeblocks: [_block(id: 1, projectHashId: 'p1', date: monday, startHour: 9, endHour: 11)],
        from: monday,
        to: addDays(monday, 1),
        now: now,
      );
      expect(stats.flows, {
        ('p1', 'p2'): const Duration(hours: 1),
        ('p1', 'p1'): const Duration(hours: 1),
        (null, 'p1'): const Duration(hours: 1),
      });
    });

    test('splits flows of overlapping timeblocks of different projects', () {
      final stats = Statistics.compute(
        recordings: [_recording(1, 'p3', DateTime(2026, 10, 19, 9), DateTime(2026, 10, 19, 10))],
        timeblocks: [
          _block(id: 1, projectHashId: 'p1', date: monday, startHour: 9, endHour: 11),
          _block(id: 2, projectHashId: 'p2', date: monday, startHour: 9, endHour: 11),
        ],
        from: monday,
        to: addDays(monday, 1),
        now: now,
      );
      expect(stats.flows, {
        ('p1', 'p3'): const Duration(minutes: 30),
        ('p2', 'p3'): const Duration(minutes: 30),
        ('p1', null): const Duration(hours: 1),
        ('p2', null): const Duration(hours: 1),
      });
    });
  });

  group('StatisticsPeriod', () {
    final l10n = AppLocalizationsEn();

    test('week starts on Monday and has a bucket per day', () {
      final period = StatisticsPeriod.containing(PeriodType.week, DateTime(2026, 10, 25), DateTime.monday);
      expect(period.from, DateTime(2026, 10, 19));
      expect(period.to, DateTime(2026, 10, 26));
      expect(period.chartBuckets().length, 7);
      expect(period.timesheetBuckets(l10n, DateTime.monday).length, 7);
    });

    test('week starts on the given first day of the week', () {
      final period = StatisticsPeriod.containing(PeriodType.week, DateTime(2026, 10, 25), DateTime.sunday);
      expect(period.from, DateTime(2026, 10, 25));
      expect(period.to, DateTime(2026, 11, 1));
    });

    test('moves a week to the week sharing the most days when the first day of the week changes', () {
      final mondayWeek = StatisticsPeriod.containing(PeriodType.week, DateTime(2026, 10, 21), DateTime.monday);
      final sundayWeek = mondayWeek.withFirstDayOfWeek(DateTime.sunday);
      expect(sundayWeek.from, DateTime(2026, 10, 18));
      expect(sundayWeek.to, DateTime(2026, 10, 25));
      final month = StatisticsPeriod.containing(PeriodType.month, DateTime(2026, 10, 21), DateTime.monday);
      expect(month.withFirstDayOfWeek(DateTime.sunday), same(month));
    });

    test('labels calendar weeks starting on Sunday with the ISO week of most of their days', () {
      final period = StatisticsPeriod.containing(PeriodType.month, DateTime(2026, 10, 25), DateTime.sunday);
      final weeks = period.timesheetBuckets(l10n, DateTime.sunday);
      expect(weeks.map((bucket) => bucket.label), ['CW 40', 'CW 41', 'CW 42', 'CW 43', 'CW 44']);
      expect(weeks[1].from, DateTime(2026, 10, 4));
    });

    test('month uses calendar weeks for the timesheet', () {
      final period = StatisticsPeriod.containing(PeriodType.month, DateTime(2026, 10, 25), DateTime.monday);
      expect(period.dayCount, 31);
      expect(period.chartBuckets().length, 31);
      final weeks = period.timesheetBuckets(l10n, DateTime.monday);
      expect(weeks.map((bucket) => bucket.label), ['CW 40', 'CW 41', 'CW 42', 'CW 43', 'CW 44']);
      expect(weeks.first.from, DateTime(2026, 10, 1));
      expect(weeks.last.to, DateTime(2026, 11, 1));
    });

    test('year uses months', () {
      final period = StatisticsPeriod.containing(PeriodType.year, DateTime(2026, 10, 25), DateTime.monday);
      expect(period.chartBuckets().length, 12);
      expect(period.timesheetBuckets(l10n, DateTime.monday).length, 12);
    });

    test('shifts to the previous and next period', () {
      final january = StatisticsPeriod.containing(PeriodType.month, DateTime(2026, 1, 15), DateTime.monday);
      expect(january.shift(-1).from, DateTime(2025, 12, 1));
      final custom = StatisticsPeriod.custom(DateTimeRange(start: DateTime(2026, 10, 1), end: DateTime(2026, 10, 10)));
      expect(custom.dayCount, 10);
      expect(custom.shift(1).from, DateTime(2026, 10, 11));
      expect(custom.shift(1).lastDay, DateTime(2026, 10, 20));
    });
  });

  group('helpers', () {
    test('isoWeekNumber', () {
      expect(isoWeekNumber(DateTime(2026, 1, 1)), 1);
      expect(isoWeekNumber(DateTime(2027, 1, 1)), 53);
      expect(isoWeekNumber(DateTime(2024, 12, 30)), 1);
      expect(isoWeekNumber(DateTime(2026, 10, 25)), 43);
    });

    test('formatDuration', () {
      expect(formatDuration(const Duration(minutes: 185)), '03:05');
      expect(formatDuration(const Duration(minutes: -45)), '-00:45');
    });
  });
}
