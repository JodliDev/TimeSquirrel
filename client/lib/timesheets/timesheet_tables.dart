import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../widgets/statistics/stat_table.dart';
import 'timesheet.dart';
import 'timesheet_csv.dart';

/// Content of a timesheet table, shown on the screen (see `StatTable`) and in exported PDFs.
class TimesheetTable {
  final String title;
  final String? subtitle;
  final List<String> columns;
  final List<StatTableRow> rows;
  final StatTableRow? footer;

  const TimesheetTable({required this.title, this.subtitle, required this.columns, required this.rows, this.footer});
}

TimesheetTable _matrixTable(
  AppLocalizations l10n,
  String title,
  TimesheetMatrix matrix,
  Map<String, Project> projects,
  String Function(TimesheetTotals totals) cell,
) {
  return TimesheetTable(
    title: title,
    columns: [l10n.project, for (final bucket in matrix.buckets) bucket.label, l10n.total],
    rows: [
      for (final id in sortedProjectHashIds(matrix.rows.keys, projects))
        StatTableRow(
          label: projects[id]!.name,
          color: projects[id]!.color,
          cells: [for (final totals in matrix.rows[id]!.cells) cell(totals), cell(matrix.rows[id]!.total)],
        ),
    ],
    footer: StatTableRow(
      label: l10n.total,
      cells: [for (final totals in matrix.footer.cells) cell(totals), cell(matrix.footer.total)],
    ),
  );
}

/// Billed hours per project and bucket.
TimesheetTable hoursTable(AppLocalizations l10n, TimesheetMatrix matrix, Map<String, Project> projects) => _matrixTable(
  l10n,
  l10n.timesheet,
  matrix,
  projects,
  (totals) => totals.billedDuration == Duration.zero ? '–' : formatDuration(totals.billedDuration),
);

/// Earnings per project and bucket.
TimesheetTable earningsTable(AppLocalizations l10n, TimesheetMatrix matrix, Map<String, Project> projects, String currency) =>
    _matrixTable(
      l10n,
      l10n.earningsPerProject,
      matrix,
      projects,
      (totals) => totals.amount == 0 ? '–' : formatAmount(totals.amount, currency),
    );

/// Every recording of one project, e.g. to attach to an invoice. [showBilled] adds the rounded durations.
TimesheetTable entriesTable(
  AppLocalizations l10n,
  Project project,
  List<TimesheetEntry> entries,
  String currency, {
  required bool showBilled,
}) {
  final dateFormat = DateFormat.yMd();
  final totals = TimesheetTotals.of(entries);
  String time(DateTime value) => format24hTime(TimeOfDay.fromDateTime(value));
  String rate(TimesheetEntry entry) => switch (entry.paymentType) {
    paymentTypeHourly => l10n.ratePerHour(formatAmount(entry.rate!, currency)),
    paymentTypePerTask => l10n.ratePerTask(formatAmount(entry.rate!, currency)),
    _ => '–',
  };

  return TimesheetTable(
    title: project.name,
    subtitle: '${formatHours(l10n, showBilled ? totals.billedDuration : totals.duration)} · '
        '${formatAmount(totals.amount, currency)}',
    columns: [
      l10n.recordingDescription,
      l10n.date,
      l10n.time,
      l10n.tracked,
      if (showBilled) l10n.billed,
      l10n.rate,
      l10n.amount,
    ],
    rows: [
      for (final entry in entries)
        StatTableRow(
          label: entry.description.isEmpty ? l10n.noDescription : entry.description,
          cells: [
            dateFormat.format(entry.day),
            '${time(entry.start)} – ${entry.isRunning ? l10n.recordingRunning : time(entry.end)}',
            formatDuration(entry.duration),
            if (showBilled) formatDuration(entry.billedDuration),
            rate(entry),
            entry.paymentType == paymentTypeNone ? '–' : formatAmount(entry.amount, currency),
          ],
        ),
    ],
    footer: StatTableRow(
      label: l10n.total,
      cells: [
        '',
        '',
        formatDuration(totals.duration),
        if (showBilled) formatDuration(totals.billedDuration),
        '',
        formatAmount(totals.amount, currency),
      ],
    ),
  );
}

/// One [entriesTable] per project, sorted by the project name.
List<TimesheetTable> entriesTables(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) {
  final byProject = timesheet.entriesByProject;
  return [
    for (final id in sortedProjectHashIds(byProject.keys, projects))
      entriesTable(l10n, projects[id]!, byProject[id]!, currency, showBilled: !timesheet.rounding.isNone),
  ];
}

/// Tracked time, earnings and effective hourly rates per project.
TimesheetTable ratesTable(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) {
  final byProject = timesheet.byProject;
  String rate(double? value) => value == null ? '–' : l10n.ratePerHour(formatRate(value, currency));
  StatTableRow row(String label, Project? project, TimesheetTotals totals) => StatTableRow(
    label: label,
    color: project?.color,
    cells: [
      formatDuration(totals.duration),
      formatDuration(totals.unpaidDuration),
      formatAmount(totals.amount, currency),
      rate(totals.hourlyRate),
      rate(totals.perTaskRate),
      rate(totals.effectiveRate),
    ],
  );

  return TimesheetTable(
    title: l10n.effectiveRatePerProject,
    subtitle: l10n.effectiveRatePerProjectDescription,
    columns: [
      l10n.project,
      l10n.tracked,
      l10n.unpaid,
      l10n.earned,
      l10n.paymentTypeHourly,
      l10n.paymentTypePerTask,
      l10n.effectiveRate,
    ],
    rows: [for (final id in sortedProjectHashIds(byProject.keys, projects)) row(projects[id]!.name, projects[id], byProject[id]!)],
    footer: row(l10n.total, null, timesheet.total),
  );
}
