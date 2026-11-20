import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/widgets/premium_feature.dart';

import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../statistics/statistics_period.dart';
import '../widgets/project_autocomplete_form_field.dart';
import '../widgets/statistics/statistics_period_selector.dart';
import '../widgets/statistics/stat_container.dart';
import '../widgets/statistics/statistics_sections.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> {
  StatisticsPeriod _period = StatisticsPeriod.containing(PeriodType.week, DateTime.now());
  int? _projectId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsMapProvider);
    final projects = projectsAsync.asData?.value ?? {};
    final statsAsync = ref.watch(statisticsProvider((from: _period.from, to: _period.to, projectId: _projectId)));

    Widget tab(List<Widget> children) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: 12),
          child,
        ],
      ],
    );

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.statistics),
          actions: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: SizedBox(
                  width: 150,
                  child: DropdownButtonFormField<int?>(
                    initialValue: _projectId,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: l10n.project, isDense: true),
                    items: [
                      ProjectDropdownEntry(value: null, label: l10n.allProjects, color: Colors.transparent),
                      for (final project in projects.values)
                        ProjectDropdownEntry(value: project.id, label: project.name, color: project.color),
                    ],
                    onChanged: (projectId) => setState(() => _projectId = projectId),
                  ),
                ),
              ),
            ),

          ],
          bottom: TabBar(
            labelColor: Theme.of(context).appBarTheme.foregroundColor,
            unselectedLabelColor: Theme.of(context).appBarTheme.foregroundColor?.withValues(alpha: 0.7),
            tabs: [
              Tab(text: l10n.overview),
              Tab(text: l10n.planVsActual),
              Tab(text: l10n.timesheet),
            ],
          ),
        ),
        drawer: const CategoriesDrawer(),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: PremiumFeature(child: StatisticsPeriodSelector(
                period: _period,
                onPeriodChanged: (period) => setState(() => _period = period),
                projectId: _projectId,
              )),
            ),
            Expanded(
              child: statsAsync.when(
                data: (stats) => TabBarView(
                  children: [
                    tab([
                      StatTileRow(tiles: [...periodTotalTiles(l10n, stats.total), ...sessionTiles(l10n, stats)]),
                      StatGrid(children: [
                        TimePerProjectCard(stats: stats, projects: projects),
                        TrackedTimeCard(stats: stats, period: _period, projects: projects),
                      ]),
                      ActivityHeatmapCard(
                        projectId: _projectId,
                        color: projects[_projectId]?.color,
                      ),
                    ]),
                    tab([
                      StatTileRow(tiles: [...periodTotalTiles(l10n, stats.total), ...adherenceTiles(l10n, stats.total)]),
                      StatGrid(children: [
                        PlannedActualProjectCard(stats: stats, projects: projects),
                        PlannedActualTrendCard(stats: stats, period: _period),
                      ]),
                      DeviationTableCard(stats: stats, projects: projects),
                    ]),
                    tab([
                      TimesheetCard(stats: stats, period: _period, projects: projects),
                    ]),
                  ],
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
