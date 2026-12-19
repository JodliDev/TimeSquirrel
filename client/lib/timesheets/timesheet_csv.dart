import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import 'timesheet.dart';

/// CSV tables of the timesheets. Durations are decimal hours and amounts plain numbers,
/// so that spreadsheets and accounting tools can calculate with them.

/// Ids of [ids] that belong to an existing project, sorted by the project name.
List<String> sortedProjectHashIds(Iterable<String> ids, Map<String, Project> projects) =>
    ids.where(projects.containsKey).toList()
      ..sort((a, b) => projects[a]!.name.toLowerCase().compareTo(projects[b]!.name.toLowerCase()));

String _withCurrency(String label, String currency) => currency.isEmpty ? label : '$label ($currency)';

String _rate(double? rate) => rate == null ? '' : rate.toStringAsFixed(2);

List<List<Object?>> _matrixCsv(
  AppLocalizations l10n,
  TimesheetMatrix matrix,
  Map<String, Project> projects,
  Object Function(TimesheetTotals totals) value,
) => [
  [l10n.project, for (final bucket in matrix.buckets) bucket.label, l10n.total],
  for (final id in sortedProjectHashIds(matrix.rows.keys, projects))
    [projects[id]!.name, for (final cell in matrix.rows[id]!.cells) value(cell), value(matrix.rows[id]!.total)],
  [l10n.total, for (final cell in matrix.footer.cells) value(cell), value(matrix.footer.total)],
];

/// Billed hours per project and bucket.
List<List<Object?>> hoursCsv(AppLocalizations l10n, TimesheetMatrix matrix, Map<String, Project> projects) =>
    _matrixCsv(l10n, matrix, projects, (totals) => decimalHours(totals.billedDuration));

/// Earnings per project and bucket.
List<List<Object?>> earningsCsv(AppLocalizations l10n, TimesheetMatrix matrix, Map<String, Project> projects) =>
    _matrixCsv(l10n, matrix, projects, (totals) => totals.amount);

/// One row per recording, grouped by project.
List<List<Object?>> entriesCsv(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) {
  final byProject = timesheet.entriesByProject;
  return [
    [
      l10n.date,
      l10n.start,
      l10n.end,
      '${l10n.breaks} (h)',
      l10n.project,
      l10n.recordingDescription,
      '${l10n.tracked} (h)',
      '${l10n.billed} (h)',
      l10n.payment,
      _withCurrency(l10n.rate, currency),
      _withCurrency(l10n.amount, currency),
    ],
    for (final id in sortedProjectHashIds(byProject.keys, projects))
      for (final entry in byProject[id]!)
        [
          formatDate(entry.day),
          format24hTimeWithSeconds(entry.recording.startTime),
          entry.isRunning ? '' : format24hTimeWithSeconds(entry.recording.endTime!),
          decimalHours(entry.recording.breakDuration),
          projects[id]!.name,
          entry.description,
          decimalHours(entry.duration),
          decimalHours(entry.billedDuration),
          switch (entry.paymentType) {
            paymentTypeHourly => l10n.paymentTypeHourly,
            paymentTypePerTask => l10n.paymentTypePerTask,
            _ => l10n.paymentTypeNone,
          },
          entry.rate,
          entry.amount,
        ],
  ];
}

/// Tracked time, earnings and effective rates per project.
List<List<Object?>> ratesCsv(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) {
  final byProject = timesheet.byProject;
  List<Object?> row(String label, TimesheetTotals totals) => [
    label,
    decimalHours(totals.duration),
    decimalHours(totals.unpaidDuration),
    totals.amount,
    _rate(totals.hourlyRate),
    _rate(totals.perTaskRate),
    _rate(totals.effectiveRate),
  ];
  return [
    [
      l10n.project,
      '${l10n.tracked} (h)',
      '${l10n.unpaid} (h)',
      _withCurrency(l10n.earned, currency),
      _withCurrency('${l10n.paymentTypeHourly}/h', currency),
      _withCurrency('${l10n.paymentTypePerTask}/h', currency),
      _withCurrency('${l10n.effectiveRate}/h', currency),
    ],
    for (final id in sortedProjectHashIds(byProject.keys, projects)) row(projects[id]!.name, byProject[id]!),
    row(l10n.total, timesheet.total),
  ];
}
