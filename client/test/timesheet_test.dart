import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations_en.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/statistics/statistics_period.dart';
import 'package:time_squirrel_client/timesheets/timesheet.dart';
import 'package:time_squirrel_client/timesheets/timesheet_csv.dart';
import 'package:time_squirrel_client/timesheets/timesheet_pdf.dart';
import 'package:time_squirrel_client/timesheets/timesheet_tables.dart';
import 'package:time_squirrel_client/wall_time.dart';

Recording _recording(
  int id,
  String projectHashId,
  DateTime start,
  DateTime? end, {
  String paymentType = paymentTypeNone,
  int? payment,
  String? description,
  List<RecordingBreak> breaks = const [],
}) {
  return Recording(
    id: id,
    lastChange: DateTime(2026),
    syncIdHash: 'recording$id',
    isTeam: false,
    needsUpload: false,
    projectHashId: projectHashId,
    description: description,
    date: normalizeDate(start),
    startTime: WallTime.fromDateTime(start),
    endTime: end == null ? null : WallTime.fromDateTime(end),
    paymentType: paymentType,
    payment: payment,
    breaks: breaks,
  );
}

Project _project(int id, String name) => Project(
  id: id,
  lastChange: DateTime(2026),
  syncIdHash: 'project$id',
  isTeam: false,
  needsUpload: false,
  name: name,
  color: const Color(0xFF2196F3),
  defaultPaymentType: paymentTypeNone,
);

void main() {
  final monday = DateTime(2026, 10, 19);
  DateTime at(int day, int hour, [int minute = 0]) => DateTime(2026, 10, day, hour, minute);

  final recordings = [
    // 1:10 hourly at 60 -> 1:15 billed when rounding up to 15 min
    _recording(1, 'project1', at(19, 9), at(19, 10, 10), paymentType: paymentTypeHourly, payment: 60, description: 'Design, "v2"'),
    // 2:00 per task
    _recording(2, 'project1', at(20, 13), at(20, 15), paymentType: paymentTypePerTask, payment: 300, description: 'Logo'),
    // 1:00 unpaid
    _recording(3, 'project2', at(21, 8), at(21, 9)),
    // Running since 10:00, 0:20 until now
    _recording(4, 'project2', at(23, 10), null, paymentType: paymentTypeHourly, payment: 30),
    // Outside of the range
    _recording(5, 'project1', at(26, 8), at(26, 9), paymentType: paymentTypeHourly, payment: 60),
    // Payment type without payment counts as unpaid
    _recording(6, 'project2', at(22, 8), at(22, 8, 30), paymentType: paymentTypeHourly),
  ];

  Timesheet compute({Rounding rounding = Rounding.none, String? projectHashId}) => Timesheet.compute(
    recordings: recordings,
    from: monday,
    to: addDays(monday, 7),
    rounding: rounding,
    projectHashId: projectHashId,
    now: at(23, 10, 20),
  );

  group('Rounding', () {
    const duration = Duration(minutes: 22, seconds: 30);

    test('rounds to the selected step and method', () {
      expect(Rounding.none.apply(duration), duration);
      expect(const Rounding(15).apply(duration), const Duration(minutes: 30));
      expect(const Rounding(15, RoundingMethod.up).apply(const Duration(minutes: 16)), const Duration(minutes: 30));
      expect(const Rounding(15, RoundingMethod.down).apply(duration), const Duration(minutes: 15));
      expect(const Rounding(6, RoundingMethod.nearest).apply(duration), const Duration(minutes: 24));
    });

    test('is stored and parsed', () {
      const rounding = Rounding(15, RoundingMethod.up);
      expect(Rounding.parse(rounding.serialize()), rounding);
      expect(Rounding.parse(null), Rounding.none);
      expect(Rounding.parse('7:up'), Rounding.none);
      expect(Rounding.parse('garbage'), Rounding.none);
    });
  });

  group('Timesheet', () {
    test('computes durations and amounts without rounding', () {
      final timesheet = compute();
      expect(timesheet.entries.map((e) => e.recording.id), [1, 2, 3, 6, 4]);
      final total = timesheet.total;
      expect(total.duration, const Duration(hours: 4, minutes: 60));
      // 70 min * 60/h = 70, per task 300, running 20 min * 30/h = 10
      expect(total.amount, 70 + 300 + 10);
      expect(total.unpaidDuration, const Duration(hours: 1, minutes: 30));
      expect(total.perTaskCount, 1);
      expect(total.effectiveRate, closeTo(380 / 5, 0.001));
      expect(total.paidShare, closeTo(3.5 / 5, 0.001));
      expect(timesheet.entries.last.isRunning, isTrue);
    });

    test('rounds every entry before calculating hourly payments', () {
      final total = compute(rounding: const Rounding(15, RoundingMethod.up)).total;
      // 1:15 + 2:00 + 1:00 + 0:30 + 0:30
      expect(total.billedDuration, const Duration(hours: 5, minutes: 15));
      expect(total.duration, const Duration(hours: 5));
      expect(total.amount, 75 + 300 + 15);
    });

    test('computes rates per project', () {
      final project1 = compute().byProject['project1']!;
      expect(project1.hourlyRate, closeTo(60, 0.001));
      expect(project1.perTaskRate, closeTo(150, 0.001));
      expect(project1.effectiveRate, closeTo(370 / (190 / 60), 0.001));
      expect(compute(projectHashId: 'project2').total.amount, 10);
    });

    test('sums per project and bucket', () {
      final timesheet = compute();
      final buckets = StatisticsPeriod.containing(PeriodType.week, monday, DateTime.monday).timesheetBuckets(AppLocalizationsEn(), DateTime.monday);
      final matrix = timesheet.matrix(buckets);
      expect(matrix.buckets.length, 7);
      expect(matrix.rows['project1']!.cells[0].amount, 70);
      expect(matrix.rows['project1']!.cells[1].amount, 300);
      expect(matrix.rows['project2']!.cells[2].duration, const Duration(hours: 1));
      expect(matrix.footer.total.amount, 380);
    });
  });

  group('CSV', () {
    final l10n = AppLocalizationsEn();
    final projects = {'project1': _project(1, 'Zeta Client'), 'project2': _project(2, 'Alpha Corp')};

    test('quotes fields where needed', () {
      expect(toCsv([['a', 'b,c', 'say "hi"', null, 3], ['line\nbreak']]), 'a,"b,c","say ""hi""",,3\r\n"line\nbreak"');
    });

    test('exports entries sorted by project name', () {
      final rows = entriesCsv(l10n, compute(), projects, '€');
      expect(rows.first.last, 'Amount (€)');
      expect(rows[1][4], 'Alpha Corp');
      final design = rows.firstWhere((row) => row[5] == 'Design, "v2"');
      expect(design, ['2026-10-19', '09:00:00', '10:10:00', '0.00', 'Zeta Client', 'Design, "v2"', '1.17', '1.17', 'Hourly', 60, 70]);
      // Running recordings have no end
      expect(rows.firstWhere((row) => row[1] == '10:00:00')[2], '');
    });

    test('exports hours, earnings and rates with a total row', () {
      final timesheet = compute();
      final matrix = timesheet.matrix(StatisticsPeriod.containing(PeriodType.week, monday, DateTime.monday).timesheetBuckets(l10n, DateTime.monday));
      final hours = hoursCsv(l10n, matrix, projects);
      expect(hours.first.length, 9);
      expect(hours.last.first, 'Total');
      expect(hours.last.last, '5.00');
      expect(earningsCsv(l10n, matrix, projects).last.last, 380);
      final rates = ratesCsv(l10n, timesheet, projects, '€');
      expect(rates.last, ['Total', '5.00', '1.50', 380, '53.33', '150.00', '76.00']);
    });
  });

  group('PDF', () {
    final l10n = AppLocalizationsEn();
    pw.Font font(String name) => pw.Font.ttf(File('assets/fonts/$name').readAsBytesSync().buffer.asByteData());
    final fonts = (regular: font('Roboto-Regular.ttf'), bold: font('Roboto-Bold.ttf'));

    test('builds all tables with currency symbols and non-Latin names over several pages', () async {
      final projects = {'project1': _project(1, 'Зета Клиент'), 'project2': _project(2, 'Alpha Corp')};
      final many = [
        for (var i = 0; i < 120; i++)
          _recording(100 + i, 'project1', at(19 + i % 7, 8), at(19 + i % 7, 9), paymentType: paymentTypeHourly, payment: 50),
      ];
      final timesheet = Timesheet.compute(
        recordings: [...recordings, ...many],
        from: monday,
        to: addDays(monday, 7),
        rounding: const Rounding(15),
        now: at(23, 10, 20),
      );
      final matrix = timesheet.matrix(StatisticsPeriod.containing(PeriodType.week, monday, DateTime.monday).timesheetBuckets(l10n, DateTime.monday));
      final bytes = await buildTimesheetPdf(
        l10n: l10n,
        fonts: fonts,
        title: l10n.timesheet,
        details: ['Oct 19 – Oct 25, 2026', l10n.allProjects],
        summary: [(l10n.earned, formatAmount(timesheet.total.amount, '€'))],
        tables: [
          hoursTable(l10n, matrix, projects),
          earningsTable(l10n, matrix, projects, '€'),
          ...entriesTables(l10n, timesheet, projects, '€'),
          ratesTable(l10n, timesheet, projects, '€'),
        ],
        now: DateTime(2026, 10, 26),
      );
      final content = latin1.decode(bytes);
      expect(content, startsWith('%PDF-'));
      expect(RegExp(r'/Type\s*/Page\b').allMatches(content).length, greaterThan(1));
    });
  });
}
