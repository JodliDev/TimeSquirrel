import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../providers/statistics_provider.dart';
import '../../statistics/statistics.dart';
import '../../statistics/statistics_period.dart';
import 'activity_heatmap.dart';
import 'duration_charts.dart';
import 'stat_card.dart';
import 'stat_table.dart';

/// Number of weeks shown in the [ActivityHeatmapCard].
const int heatmapWeeks = 26;

String formatHours(AppLocalizations l10n, Duration duration) => l10n.hoursShort(formatHoursMinutes(duration));

String formatSignedHours(AppLocalizations l10n, Duration duration) =>
    '${duration > Duration.zero ? '+' : ''}${formatHours(l10n, duration)}';

String formatPercent(double? value) => value == null ? '–' : '${(value * 100).round()} %';

/// Entries of [times] whose project still exists, sorted by project id so colors and order stay stable.
List<(Project, StatTimes)> _withProjects(Map<int, StatTimes> times, Map<int, Project> projects) {
  final ids = times.keys.where(projects.containsKey).toList()..sort();
  return [for (final id in ids) (projects[id]!, times[id]!)];
}

typedef ProjectQuickStats = ({Duration total, Duration week, Duration month, DateTime? lastRecorded});

/// Tracked time of [projectId] in total, this week and this month, using the statistics of [allTimeStatisticsProvider].
ProjectQuickStats projectQuickStats(Statistics allTime, int projectId) {
  final now = DateTime.now();
  final week = StatisticsPeriod.containing(PeriodType.week, now);
  final month = StatisticsPeriod.containing(PeriodType.month, now);
  return (
    total: allTime.totalBetween(allTime.from, allTime.to, projectId).recorded,
    week: allTime.totalBetween(week.from, week.to, projectId).recorded,
    month: allTime.totalBetween(month.from, month.to, projectId).recorded,
    lastRecorded: allTime.lastRecordedDay(projectId),
  );
}

/// Tracked and planned time of [total] and their difference.
List<StatTile> periodTotalTiles(AppLocalizations l10n, StatTimes total) => [
  StatTile(label: l10n.tracked, value: formatHours(l10n, total.recorded), icon: Icons.timer_outlined),
  StatTile(label: l10n.planned, value: formatHours(l10n, total.planned), icon: Icons.event_outlined),
  StatTile(label: l10n.difference, value: formatSignedHours(l10n, total.difference), icon: Icons.compare_arrows),
];

/// Average tracked time per day and the average and longest recording.
List<StatTile> sessionTiles(AppLocalizations l10n, Statistics stats) => [
  StatTile(label: l10n.averagePerDay, value: formatHours(l10n, stats.averagePerTrackedDay), icon: Icons.today_outlined),
  StatTile(label: l10n.averageSession, value: formatHours(l10n, stats.averageSession), icon: Icons.av_timer),
  StatTile(label: l10n.longestSession, value: formatHours(l10n, stats.longestSession), icon: Icons.emoji_events_outlined),
];

/// Plan adherence and the share of unplanned time of [total].
List<StatTile> adherenceTiles(AppLocalizations l10n, StatTimes total) => [
  StatTile(
    label: l10n.planAdherence,
    value: formatPercent(total.adherence),
    description: l10n.planAdherenceDescription,
    icon: Icons.task_alt,
    width: 220,
  ),
  StatTile(
    label: l10n.unplannedTime,
    value: formatPercent(total.unplannedShare),
    description: l10n.unplannedTimeDescription,
    icon: Icons.help_outline,
    width: 220,
  ),
];

/// Donut chart of the tracked time per project.
class TimePerProjectCard extends StatelessWidget {
  final Statistics stats;
  final Map<int, Project> projects;

  const TimePerProjectCard({super.key, required this.stats, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return StatCard(
      title: l10n.timePerProject,
      child: DurationDonutChart(
        totalLabel: l10n.total,
        slices: [
          for (final (project, times) in _withProjects(stats.byProject, projects))
            (color: project.color, duration: times.recorded, label: project.name),
        ],
      ),
    );
  }
}

/// Stacked bars of the tracked time per bucket of [period] and project.
class TrackedTimeCard extends StatelessWidget {
  final Statistics stats;
  final StatisticsPeriod period;
  final Map<int, Project> projects;

  const TrackedTimeCard({super.key, required this.stats, required this.period, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final usedProjects = _withProjects(stats.byProject, projects).where((entry) => entry.$2.recorded > Duration.zero);
    return StatCard(
      title: l10n.trackedTime,
      child: DurationBarChart(
        groups: [
          for (final bucket in period.chartBuckets())
            BarGroup(bucket.label, [
              [
                for (final (project, times) in _withProjects(stats.byProjectBetween(bucket.from, bucket.to), projects))
                  (color: project.color, duration: times.recorded, label: project.name),
              ],
            ]),
        ],
        legend: usedProjects.length < 2
            ? const []
            : [for (final (project, _) in usedProjects) (color: project.color, label: project.name)],
      ),
    );
  }
}

/// Grouped bars of the planned and tracked time per project.
class PlannedActualProjectCard extends StatelessWidget {
  final Statistics stats;
  final Map<int, Project> projects;

  const PlannedActualProjectCard({super.key, required this.stats, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    final entries = _withProjects(stats.byProject, projects)
      ..sort((a, b) => (b.$2.planned + b.$2.recorded).compareTo(a.$2.planned + a.$2.recorded));
    return StatCard(
      title: l10n.plannedVsActualPerProject,
      child: DurationBarChart(
        groups: [
          for (final (project, times) in entries)
            BarGroup(project.name, [
              [(color: project.color.withValues(alpha: 0.35), duration: times.planned, label: l10n.planned)],
              [(color: project.color, duration: times.recorded, label: l10n.actual)],
            ]),
        ],
        legend: [
          (color: mutedColor.withValues(alpha: 0.35), label: l10n.planned),
          (color: mutedColor, label: l10n.actual),
        ],
      ),
    );
  }
}

/// Lines of the total planned and tracked time per bucket of [period].
class PlannedActualTrendCard extends StatelessWidget {
  final Statistics stats;
  final StatisticsPeriod period;

  const PlannedActualTrendCard({super.key, required this.stats, required this.period});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final buckets = period.chartBuckets();
    final totals = [for (final bucket in buckets) stats.totalBetween(bucket.from, bucket.to)];
    return StatCard(
      title: l10n.plannedVsActualOverTime,
      child: DurationLineChart(
        labels: [for (final bucket in buckets) bucket.label],
        series: [
          (label: l10n.planned, color: colorScheme.secondary, values: [for (final t in totals) t.planned], dashed: true),
          (label: l10n.actual, color: colorScheme.primary, values: [for (final t in totals) t.recorded], dashed: false),
        ],
      ),
    );
  }
}

/// Table of planned and tracked time per project, sorted by the largest deviation.
class DeviationTableCard extends StatelessWidget {
  final Statistics stats;
  final Map<int, Project> projects;

  const DeviationTableCard({super.key, required this.stats, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final entries = _withProjects(stats.byProject, projects)
      ..sort((a, b) => b.$2.difference.abs().compareTo(a.$2.difference.abs()));

    StatTableRow row(String label, Color? color, StatTimes times) => StatTableRow(
      label: label,
      color: color,
      cells: [
        formatHours(l10n, times.planned),
        formatHours(l10n, times.recorded),
        formatSignedHours(l10n, times.difference),
        formatPercent(times.planned == Duration.zero ? null : times.recorded.inSeconds / times.planned.inSeconds),
      ],
    );

    return StatCard(
      title: l10n.deviationPerProject,
      child: entries.isEmpty
          ? const NoStatData()
          : StatTable(
              columns: [l10n.project, l10n.planned, l10n.actual, l10n.difference, '%'],
              rows: [for (final (project, times) in entries) row(project.name, project.color, times)],
              footer: row(l10n.total, null, stats.total),
            ),
    );
  }
}

/// Table of the tracked time per project and timesheet bucket of [period].
class TimesheetCard extends StatelessWidget {
  final Statistics stats;
  final StatisticsPeriod period;
  final Map<int, Project> projects;

  const TimesheetCard({super.key, required this.stats, required this.period, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final buckets = period.timesheetBuckets(l10n);
    final entries = _withProjects(stats.byProject, projects).where((entry) => entry.$2.recorded > Duration.zero);
    String cell(Duration duration) => duration == Duration.zero ? '–' : formatHoursMinutes(duration);

    return StatCard(
      title: l10n.timesheet,
      subtitle: period.label(),
      child: entries.isEmpty
          ? const NoStatData()
          : StatTable(
              columns: [l10n.project, for (final bucket in buckets) bucket.label, l10n.total],
              rows: [
                for (final (project, times) in entries)
                  StatTableRow(
                    label: project.name,
                    color: project.color,
                    cells: [
                      for (final bucket in buckets) cell(stats.totalBetween(bucket.from, bucket.to, project.id).recorded),
                      cell(times.recorded),
                    ],
                  ),
              ],
              footer: StatTableRow(
                label: l10n.total,
                cells: [
                  for (final bucket in buckets) cell(stats.totalBetween(bucket.from, bucket.to).recorded),
                  cell(stats.total.recorded),
                ],
              ),
            ),
    );
  }
}

/// Heatmap of the tracked time per day of the last [heatmapWeeks] weeks, optionally only of [projectId].
class ActivityHeatmapCard extends ConsumerWidget {
  final int? projectId;
  final Color? color;

  const ActivityHeatmapCard({super.key, this.projectId, this.color});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final today = normalizeDate(DateTime.now());
    final from = addDays(startOfWeek(today), -7 * (heatmapWeeks - 1));
    final to = addDays(today, 1);
    final stats = ref.watch(statisticsProvider((from: from, to: to, projectId: projectId))).asData?.value;

    return StatCard(
      title: l10n.activity,
      child: ActivityHeatmap(
        perDay: stats?.recordedPerDay ?? const {},
        from: from,
        to: to,
        color: color ?? Theme.of(context).colorScheme.primary,
      ),
    );
  }
}
