import 'package:clock/clock.dart';
import 'dart:math';

import 'package:kalender/kalender.dart';

import '../database/database.dart';
import '../methods.dart';
import '../widgets/calendar_event.dart';

typedef _Interval = TimeInterval;

/// Source and target of a flow from planned to recorded time.
/// A null [planned] project means the time was recorded outside of any timeblock,
/// a null [recorded] project means the planned time was not tracked at all.
typedef FlowKey = (String? planned, String? recorded);

/// Accumulated recorded and planned times, e.g. of one project on one day.
class StatTimes {
  Duration recorded = Duration.zero;
  Duration planned = Duration.zero;

  /// Recorded time that lies within a timeblock of the same project.
  Duration matched = Duration.zero;

  /// Recorded time that lies within no timeblock at all.
  Duration unplanned = Duration.zero;

  /// Recorded minus planned time. Positive if more time was recorded than planned.
  Duration get difference => recorded - planned;

  /// Share of the planned time that was actually spent on the planned project. Null if nothing was planned.
  double? get adherence => planned == Duration.zero ? null : matched.inSeconds / planned.inSeconds;

  /// Share of the recorded time that was not planned at all. Null if nothing was recorded.
  double? get unplannedShare => recorded == Duration.zero ? null : unplanned.inSeconds / recorded.inSeconds;

  void add(StatTimes other) {
    recorded += other.recorded;
    planned += other.planned;
    matched += other.matched;
    unplanned += other.unplanned;
  }
}

class StatEvent {
  DateTime start;
  DateTime end;
  Timeblock timeblock;

  StatEvent(
    this.start,
    this.end,
    this.timeblock,
  );
}

/// Recorded and planned times per day and project for all days from [from] (inclusive) to [to] (exclusive).
class Statistics {
  final DateTime from;
  final DateTime to;

  /// Times per day and project. Days and projects without any time are missing.
  final Map<DateTime, Map<String, StatTimes>> days;

  /// Durations of all recordings in the range (without their breaks).
  final List<Duration> sessions;

  /// Time that was planned for one project and recorded on another (or the same) project, summed over the whole range.
  /// See [FlowKey] for time without a timeblock or without a recording.
  final Map<FlowKey, Duration> flows;

  Statistics._(this.from, this.to, this.days, this.sessions, this.flows);

  /// Computes the statistics of [recordings] and [timeblocks] between [from] and [to].
  /// Recurring timeblocks are expanded and overrides are applied. Open recordings and active timeblocks count up to
  /// [now], future timeblocks are not included.
  /// If [projectHashId] is set, only entries of that project are considered.
  factory Statistics.compute({
    required List<Recording> recordings,
    required List<Timeblock> timeblocks,
    required DateTime from,
    required DateTime to,
    DateTime? now,
    String? projectHashId,
  }) {
    from = normalizeDate(from);
    to = normalizeDate(to);
    final current = now ?? clock.now();
    final recordedByDay = <DateTime, Map<String, List<_Interval>>>{};
    final plannedByDay = <DateTime, Map<String, List<_Interval>>>{};
    final sessions = <Duration>[];

    for (final recording in recordings) {
      if (projectHashId != null && recording.projectHashId != projectHashId) {
        continue;
      }
      final day = normalizeDate(recording.date);
      if (day.isBefore(from) || !day.isBefore(to)) {
        continue;
      }
      // Breaks split a recording into several intervals, but it is still one session
      final intervals = recording.workIntervals(current);
      if (intervals.isEmpty) {
        continue;
      }
      sessions.add(_sum(intervals));
      recordedByDay
          .putIfAbsent(day, () => {})
          .putIfAbsent(recording.projectHashId, () => [])
          .addAll(intervals);
    }

    final split = CalendarEventsController.splitOverrides(timeblocks);
    final occurrences = <StatEvent>[];
    final plannedTo = current.isBefore(to) ? current : to;
    if (from.isBefore(plannedTo)) {
      CalendarEventsController.generateOccurrencesForRange(
        split.timeblocks,
        split.overrides,
        KalenderDateTimeRange(start: from, end: plannedTo),
          (eventId, start, end, timeblock) {
            occurrences.add(StatEvent(start, end.isAfter(plannedTo) ? plannedTo : end, timeblock));
          }
      );
    }
    for (final occurrence in occurrences) {
      final blockProjectHashId = occurrence.timeblock.projectHashId;
      if (projectHashId != null && blockProjectHashId != projectHashId) {
        continue;
      }
      if (!occurrence.end.isAfter(occurrence.start)) {
        continue;
      }
      plannedByDay
          .putIfAbsent(normalizeDate(occurrence.start), () => {})
          .putIfAbsent(blockProjectHashId, () => [])
          .add((start: occurrence.start, end: occurrence.end));
    }

    final days = <DateTime, Map<String, StatTimes>>{};
    final flows = <FlowKey, Duration>{};
    for (final day in {...recordedByDay.keys, ...plannedByDay.keys}) {
      final recordedProjects = recordedByDay[day] ?? const {};
      final plannedProjects = (plannedByDay[day] ?? const {}).map((id, intervals) => MapEntry(id, _merge(intervals)));
      final allPlanned = _merge([for (final intervals in plannedProjects.values) ...intervals]);
      final dayTimes = days[day] = {};

      for (final MapEntry(key: id, value: intervals) in plannedProjects.entries) {
        dayTimes.putIfAbsent(id, StatTimes.new).planned = _sum(intervals);
      }
      for (final MapEntry(key: id, value: intervals) in recordedProjects.entries) {
        final times = dayTimes.putIfAbsent(id, StatTimes.new);
        for (final interval in intervals) {
          final duration = interval.end.difference(interval.start);
          times.recorded += duration;
          times.matched += _overlap(interval, plannedProjects[id] ?? const []);
          times.unplanned += duration - _overlap(interval, allPlanned);
        }
      }
      _addFlows(flows, plannedProjects, recordedProjects);
    }

    return Statistics._(from, to, days, sessions, flows);
  }

  /// Adds the flows from the [planned] to the [recorded] time of one day to [flows].
  /// [planned] intervals must be merged per project, [recorded] intervals are counted individually.
  ///
  /// The day is split at every start and end of an interval. Within each slice:
  /// - Recorded time of a planned project flows from that project to itself.
  /// - Other recorded time is split evenly over the planned projects, or flows from "unplanned" if nothing is planned.
  /// - Planned projects that received no recorded time flow to "not tracked".
  static void _addFlows(
    Map<FlowKey, Duration> flows,
    Map<String, List<_Interval>> planned,
    Map<String, List<_Interval>> recorded,
  ) {
    void add(String? from, String? to, Duration duration) {
      if (duration > Duration.zero) {
        flows.update((from, to), (value) => value + duration, ifAbsent: () => duration);
      }
    }

    bool covers(_Interval interval, DateTime start, DateTime end) =>
        !interval.start.isAfter(start) && !interval.end.isBefore(end);

    final boundaries = {
      for (final intervals in [...planned.values, ...recorded.values])
        for (final interval in intervals) ...[interval.start, interval.end],
    }.toList()..sort();

    for (var i = 0; i + 1 < boundaries.length; i++) {
      final start = boundaries[i];
      final end = boundaries[i + 1];
      final duration = end.difference(start);
      final activePlanned = {
        for (final MapEntry(key: id, value: intervals) in planned.entries)
          if (intervals.any((interval) => covers(interval, start, end))) id,
      };
      final attributed = <String>{};

      for (final MapEntry(key: id, value: intervals) in recorded.entries) {
        final count = intervals.where((interval) => covers(interval, start, end)).length;
        if (count == 0) {
          continue;
        }
        final recordedDuration = duration * count;
        if (activePlanned.contains(id)) {
          add(id, id, recordedDuration);
          attributed.add(id);
        } else if (activePlanned.isEmpty) {
          add(null, id, recordedDuration);
        } else {
          for (final plannedId in activePlanned) {
            add(plannedId, id, recordedDuration ~/ activePlanned.length);
          }
          attributed.addAll(activePlanned);
        }
      }
      for (final plannedId in activePlanned) {
        if (!attributed.contains(plannedId)) {
          add(plannedId, null, duration);
        }
      }
    }
  }

  /// Merges overlapping intervals so no time is counted twice.
  static List<_Interval> _merge(List<_Interval> intervals) {
    final sorted = [...intervals]..sort((a, b) => a.start.compareTo(b.start));
    final merged = <_Interval>[];
    for (final interval in sorted) {
      if (merged.isNotEmpty && !interval.start.isAfter(merged.last.end)) {
        if (interval.end.isAfter(merged.last.end)) {
          merged.last = (start: merged.last.start, end: interval.end);
        }
      } else {
        merged.add(interval);
      }
    }
    return merged;
  }

  static Duration _sum(List<_Interval> intervals) {
    return intervals.fold(Duration.zero, (sum, interval) => sum + interval.end.difference(interval.start));
  }

  /// Time of [interval] that lies within [merged], which must not overlap each other.
  static Duration _overlap(_Interval interval, List<_Interval> merged) {
    var overlap = Duration.zero;
    for (final other in merged) {
      final start = interval.start.isAfter(other.start) ? interval.start : other.start;
      final end = interval.end.isBefore(other.end) ? interval.end : other.end;
      if (end.isAfter(start)) {
        overlap += end.difference(start);
      }
    }
    return overlap;
  }

  /// Times of all days from [from] (inclusive) to [to] (exclusive) per project.
  Map<String, StatTimes> byProjectBetween(DateTime from, DateTime to) {
    final result = <String, StatTimes>{};
    for (final MapEntry(key: day, value: projects) in days.entries) {
      if (day.isBefore(from) || !day.isBefore(to)) {
        continue;
      }
      for (final MapEntry(key: id, value: times) in projects.entries) {
        result.putIfAbsent(id, StatTimes.new).add(times);
      }
    }
    return result;
  }

  /// Times of all days from [from] (inclusive) to [to] (exclusive), optionally only of [projectHashId].
  StatTimes totalBetween(DateTime from, DateTime to, [String? projectHashId]) {
    final total = StatTimes();
    for (final MapEntry(key: id, value: times) in byProjectBetween(from, to).entries) {
      if (projectHashId == null || id == projectHashId) {
        total.add(times);
      }
    }
    return total;
  }

  /// Times of the whole range per project.
  Map<String, StatTimes> get byProject => byProjectBetween(from, to);

  /// Times of the whole range.
  StatTimes get total => totalBetween(from, to);

  /// Recorded time per day.
  Map<DateTime, Duration> get recordedPerDay => {
    for (final MapEntry(key: day, value: projects) in days.entries)
      day: projects.values.fold(Duration.zero, (sum, times) => sum + times.recorded),
  };

  /// Id of the project with the most recorded time per day. Days without recorded time are omitted.
  Map<DateTime, String> get topProjectPerDay {
    final result = <DateTime, String>{};
    for (final MapEntry(key: day, value: projects) in days.entries) {
      MapEntry<String, StatTimes>? top;
      for (final entry in projects.entries) {
        if (entry.value.recorded > (top?.value.recorded ?? Duration.zero)) top = entry;
      }
      if (top != null) result[day] = top.key;
    }
    return result;
  }

  /// Number of days with recorded time.
  int get trackedDayCount => recordedPerDay.values.where((duration) => duration > Duration.zero).length;

  /// Average recorded time of the days with recorded time.
  Duration get averagePerTrackedDay => trackedDayCount == 0 ? Duration.zero : total.recorded ~/ trackedDayCount;

  Duration get longestSession => sessions.isEmpty ? Duration.zero : sessions.reduce((a, b) => a > b ? a : b);

  Duration get averageSession => sessions.isEmpty ? Duration.zero : sessions.reduce((a, b) => a + b) ~/ sessions.length;

  /// Latest day with recorded time of [projectHashId].
  DateTime? lastRecordedDay(String projectHashId) {
    DateTime? last;
    for (final MapEntry(key: day, value: projects) in days.entries) {
      if ((projects[projectHashId]?.recorded ?? Duration.zero) > Duration.zero && (last == null || day.isAfter(last))) {
        last = day;
      }
    }
    return last;
  }

  /// Hours of [duration] as a fractional number, as used by charts.
  static double hours(Duration duration) => max(0.0, duration.inSeconds / 3600);
}
