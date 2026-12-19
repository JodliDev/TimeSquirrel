import 'package:clock/clock.dart';
import 'dart:convert';
import 'dart:typed_data';

import '../constants.dart';
import '../database/database.dart';
import '../methods.dart';
import '../statistics/statistics_period.dart';

enum RoundingMethod { nearest, up, down }

/// Rounding of the duration of each recording to a multiple of [minutes], as commonly used for invoices.
class Rounding {
  /// Step the durations are rounded to. 0 means no rounding.
  final int minutes;
  final RoundingMethod method;

  const Rounding(this.minutes, [this.method = RoundingMethod.nearest]);

  static const none = Rounding(0);

  /// Steps that can be selected, in minutes. 0 means no rounding.
  static const steps = [0, 5, 10, 15, 30, 60, 90, 120];

  bool get isNone => minutes <= 0;

  Duration apply(Duration duration) {
    if (isNone) return duration;
    final step = minutes * Duration.secondsPerMinute;
    final count = duration.inSeconds / step;
    final rounded = switch (method) {
      RoundingMethod.nearest => count.round(),
      RoundingMethod.up => count.ceil(),
      RoundingMethod.down => count.floor(),
    };
    return Duration(seconds: rounded * step);
  }

  /// Stored form, e.g. `15:up`.
  String serialize() => '$minutes:${method.name}';

  static Rounding parse(String? value) {
    final parts = value?.split(':');
    if (parts == null || parts.length != 2) return none;
    final minutes = int.tryParse(parts[0]);
    final method = RoundingMethod.values.where((m) => m.name == parts[1]).firstOrNull;
    if (minutes == null || method == null || !steps.contains(minutes)) return none;
    return Rounding(minutes, method);
  }

  @override
  bool operator ==(Object other) => other is Rounding && other.minutes == minutes && other.method == method;

  @override
  int get hashCode => Object.hash(minutes, method);
}

/// A single recording as it appears on a timesheet.
class TimesheetEntry {
  final Recording recording;
  final DateTime day;
  final DateTime start;
  final DateTime end;

  /// Whether the recording is still running, so [end] is the current time.
  final bool isRunning;

  /// Time that was actually tracked, without breaks.
  final Duration duration;

  /// [duration] after rounding. Used for hours and hourly payments.
  final Duration billedDuration;

  /// Earned amount in whole currency units.
  final int amount;

  TimesheetEntry._(this.recording, this.day, this.start, this.end, this.isRunning, this.duration, this.billedDuration, this.amount);

  String get projectHashId => recording.projectHashId;

  String get paymentType => recording.payment == null ? paymentTypeNone : recording.paymentType;

  /// Hourly rate or payment per task, depending on [paymentType]. Null if the recording is not paid.
  int? get rate => paymentType == paymentTypeNone ? null : recording.payment;

  String get description => recording.description?.trim() ?? '';
}

/// Sums of a number of [TimesheetEntry]s.
class TimesheetTotals {
  Duration duration = Duration.zero;
  Duration billedDuration = Duration.zero;
  int amount = 0;

  /// Tracked time and earnings per payment type.
  Duration hourlyDuration = Duration.zero;
  int hourlyAmount = 0;
  Duration perTaskDuration = Duration.zero;
  int perTaskAmount = 0;
  int perTaskCount = 0;
  Duration unpaidDuration = Duration.zero;

  TimesheetTotals();

  factory TimesheetTotals.of(Iterable<TimesheetEntry> entries) {
    final totals = TimesheetTotals();
    for (final entry in entries) {
      totals.add(entry);
    }
    return totals;
  }

  void add(TimesheetEntry entry) {
    duration += entry.duration;
    billedDuration += entry.billedDuration;
    amount += entry.amount;
    switch (entry.paymentType) {
      case paymentTypeHourly:
        hourlyDuration += entry.duration;
        hourlyAmount += entry.amount;
      case paymentTypePerTask:
        perTaskDuration += entry.duration;
        perTaskAmount += entry.amount;
        perTaskCount++;
      default:
        unpaidDuration += entry.duration;
    }
  }

  static double? _perHour(int amount, Duration duration) =>
      duration <= Duration.zero ? null : amount / (duration.inSeconds / Duration.secondsPerHour);

  /// Earnings per actually tracked hour, including unpaid time. Null if nothing was tracked.
  double? get effectiveRate => _perHour(amount, duration);

  /// Average earnings per tracked hour of hourly paid work (differs from the rate due to rounding).
  double? get hourlyRate => _perHour(hourlyAmount, hourlyDuration);

  /// Earnings per tracked hour of work paid per task.
  double? get perTaskRate => _perHour(perTaskAmount, perTaskDuration);

  /// Share of the tracked time that is paid. Null if nothing was tracked.
  double? get paidShare => duration <= Duration.zero ? null : 1 - unpaidDuration.inSeconds / duration.inSeconds;
}

/// All recordings from [from] (inclusive) to [to] (exclusive) with their rounded durations and earnings.
class Timesheet {
  final DateTime from;
  final DateTime to;
  final Rounding rounding;

  /// Sorted by start time.
  final List<TimesheetEntry> entries;

  Timesheet._(this.from, this.to, this.rounding, this.entries);

  /// Builds the timesheet of [recordings] between [from] and [to], optionally only of [projectHashId].
  /// Running recordings count up to [now].
  factory Timesheet.compute({
    required List<Recording> recordings,
    required DateTime from,
    required DateTime to,
    Rounding rounding = Rounding.none,
    String? projectHashId,
    DateTime? now,
  }) {
    from = normalizeDate(from);
    to = normalizeDate(to);
    final current = now ?? clock.now();
    final entries = <TimesheetEntry>[];
    for (final recording in recordings) {
      if (projectHashId != null && recording.projectHashId != projectHashId) continue;
      final day = normalizeDate(recording.date);
      if (day.isBefore(from) || !day.isBefore(to)) continue;

      final start = recording.startDateTime;
      final isRunning = recording.endDateTime == null;
      var end = recording.endDateTime ?? current;
      // Recordings never span over midnight, but an open recording of a previous day might not be split yet
      final nextDay = addDays(day, 1);
      if (end.isAfter(nextDay)) end = nextDay;
      if (!end.isAfter(start)) continue;

      final duration = recording.workDuration(current);
      final billed = rounding.apply(duration);
      final payment = recording.payment;
      final amount = switch (recording.paymentType) {
        _ when payment == null => 0,
        paymentTypeHourly => (payment * billed.inSeconds / Duration.secondsPerHour).round(),
        paymentTypePerTask => payment,
        _ => 0,
      };
      entries.add(TimesheetEntry._(recording, day, start, end, isRunning, duration, billed, amount));
    }
    entries.sort((a, b) => a.start.compareTo(b.start));
    return Timesheet._(from, to, rounding, entries);
  }

  TimesheetTotals get total => TimesheetTotals.of(entries);

  /// Entries per project, in the order of their first entry.
  Map<String, List<TimesheetEntry>> get entriesByProject {
    final result = <String, List<TimesheetEntry>>{};
    for (final entry in entries) {
      result.putIfAbsent(entry.projectHashId, () => []).add(entry);
    }
    return result;
  }

  Map<String, TimesheetTotals> get byProject =>
      entriesByProject.map((id, entries) => MapEntry(id, TimesheetTotals.of(entries)));

  /// Totals of the entries from [from] (inclusive) to [to] (exclusive), optionally only of [projectHashId].
  TimesheetTotals totalBetween(DateTime from, DateTime to, [String? projectHashId]) => TimesheetTotals.of(entries.where(
    (entry) => !entry.day.isBefore(from) && entry.day.isBefore(to) && (projectHashId == null || entry.projectHashId == projectHashId),
  ));

  /// Totals per project (rows) and bucket (columns), e.g. for a table of hours per day.
  TimesheetMatrix matrix(List<StatBucket> buckets) {
    final byProject = this.byProject;
    return TimesheetMatrix(
      buckets: buckets,
      rows: {
        for (final MapEntry(key: id, value: total) in byProject.entries)
          id: (cells: [for (final bucket in buckets) totalBetween(bucket.from, bucket.to, id)], total: total),
      },
      footer: (cells: [for (final bucket in buckets) totalBetween(bucket.from, bucket.to)], total: total),
    );
  }
}

typedef TimesheetMatrixRow = ({List<TimesheetTotals> cells, TimesheetTotals total});

/// See [Timesheet.matrix].
class TimesheetMatrix {
  final List<StatBucket> buckets;

  /// Rows per project id.
  final Map<String, TimesheetMatrixRow> rows;
  final TimesheetMatrixRow footer;

  const TimesheetMatrix({required this.buckets, required this.rows, required this.footer});
}

/// Hours as a decimal number with two digits, as used in CSV files (e.g. `1.75`).
String decimalHours(Duration duration) => (duration.inSeconds / Duration.secondsPerHour).toStringAsFixed(2);

/// UTF-8 bytes of [csv] with a byte order mark, so that spreadsheet apps like Excel detect the encoding
/// (e.g. of currency symbols).
Uint8List csvBytes(String csv) => utf8.encode('\uFEFF$csv');

/// File name of an exported timesheet, e.g. `timesheet_hours_2026-12-07_2026-12-13.csv`.
/// [to] is exclusive, the file name shows the last included day.
String timesheetFileName(String kind, DateTime from, DateTime to, String extension) =>
    'timesheet_${kind}_${formatDate(from)}_${formatDate(addDays(to, -1))}.$extension';

/// Encodes [rows] as CSV (RFC 4180), quoting fields where needed.
String toCsv(List<List<Object?>> rows) {
  String field(Object? value) {
    final text = value?.toString() ?? '';
    if (text.contains(RegExp(r'[",\r\n]')) || text.trim() != text) {
      return '"${text.replaceAll('"', '""')}"';
    }
    return text;
  }

  return rows.map((row) => row.map(field).join(',')).join('\r\n');
}
