import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../providers/tasks_provider.dart';
import '../statistics/statistics_period.dart';
import '../widgets/project_dialog.dart';
import '../widgets/statistics/statistics_period_selector.dart';
import '../widgets/statistics/stat_card.dart';
import '../widgets/statistics/statistics_sections.dart';
import '../widgets/statistics/task_progress_bar.dart';
import '../widgets/task_list.dart';

/// Statistics and tasks of a single project.
class ProjectDetailScreen extends ConsumerStatefulWidget {
  final int projectId;

  const ProjectDetailScreen({super.key, required this.projectId});

  @override
  ConsumerState<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends ConsumerState<ProjectDetailScreen> {
  StatisticsPeriod _period = StatisticsPeriod.containing(PeriodType.week, DateTime.now());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsProvider);
    final project = projectsAsync.asData?.value.where((p) => p.id == widget.projectId).firstOrNull;
    final allTime = ref.watch(allTimeStatisticsProvider).asData?.value;
    final stats = ref.watch(statisticsProvider((from: _period.from, to: _period.to, projectId: widget.projectId))).asData?.value;
    final tasks = ref.watch(tasksForProjectProvider(widget.projectId)).asData?.value ?? const [];

    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.project)),
        body: Center(
          child: projectsAsync.isLoading ? const CircularProgressIndicator() : Text(l10n.noProjectsYet),
        ),
      );
    }

    final quickStats = allTime == null ? null : projectQuickStats(allTime, project.id);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(backgroundColor: project.color, radius: 10),
            const SizedBox(width: 12),
            Expanded(child: Text(project.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: l10n.editProject,
            onPressed: () => ProjectDialog.show(context, initialProject: project),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (quickStats != null)
            StatTileRow(tiles: [
              StatTile(label: l10n.total, value: formatHours(l10n, quickStats.total), icon: Icons.timer_outlined),
              StatTile(label: l10n.thisWeek, value: formatHours(l10n, quickStats.week), icon: Icons.view_week_outlined),
              StatTile(label: l10n.thisMonth, value: formatHours(l10n, quickStats.month), icon: Icons.calendar_month_outlined),
              StatTile(
                label: l10n.lastRecorded,
                value: quickStats.lastRecorded == null ? '–' : DateFormat.MMMd().format(quickStats.lastRecorded!),
                icon: Icons.history,
              ),
              StatTile(
                label: l10n.openTasks,
                value: tasks.where((task) => !task.isDone).length.toString(),
                icon: Icons.checklist,
              ),
            ]),
          const SizedBox(height: 12),
          StatCard(
            title: l10n.tasks,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TaskProgressBar(projectId: project.id, color: project.color),
                const SizedBox(height: 12),
                TaskList(projectId: project.id, fontSize: 14),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ActivityHeatmapCard(projectId: project.id, color: project.color),
          const SizedBox(height: 24),
          StatisticsPeriodSelector(
            period: _period,
            onPeriodChanged: (period) => setState(() => _period = period),
          ),
          const SizedBox(height: 12),
          if (stats != null) ...[
            StatTileRow(tiles: [...periodTotalTiles(l10n, stats.total), ...adherenceTiles(l10n, stats.total)]),
            const SizedBox(height: 12),
            StatGrid(children: [
              TrackedTimeCard(stats: stats, period: _period, projects: {project.id: project}),
              PlannedActualTrendCard(stats: stats, period: _period),
            ]),
          ],
        ],
      ),
    );
  }
}
