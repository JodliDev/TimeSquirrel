import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../widgets/project_autocomplete_form_field.dart';
import '../widgets/statistics/period_selector.dart';
import '../widgets/statistics/stat_container.dart';
import '../widgets/statistics/statistics_sections.dart';

class StatisticsScreen extends ConsumerStatefulWidget {
  const StatisticsScreen({super.key});

  @override
  ConsumerState<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends ConsumerState<StatisticsScreen> with SelectedPeriodState<StatisticsScreen> {
  String? _projectHashId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsMapProvider);
    final projects = projectsAsync.asData?.value ?? {};
    final statsAsync = ref.watch(statisticsProvider((from: selectedPeriod.from, to: selectedPeriod.to, projectHashId: _projectHashId)));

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
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.statistics),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.overview),
              Tab(text: l10n.planVsActual),
            ],
          ),
          actions: [
            ProjectAutocompleteFormField(
              width: 220,
              tiny: true,
              value: _projectHashId,
              onChanged: (project) => setState(() => _projectHashId = project.syncIdHash),
              onAllSelected: () => setState(() => _projectHashId = null),
            ),
          ],
        ),
        drawer: const CategoriesDrawer(),
        // The period selector scrolls away with the content to leave room on small screens
        body: NestedScrollView(
          headerSliverBuilder: (context, innerBoxIsScrolled) => [
            SliverToBoxAdapter(
              child: PeriodSelector(period: selectedPeriod, onChanged: (period) => setState(() => selectedPeriod = period)),
            ),
          ],
          body: statsAsync.when(
            data: (stats) => TabBarView(
              children: [
                tab([
                  StatTileRow(tiles: [...periodTotalTiles(l10n, stats.total), ...sessionTiles(l10n, stats)]),
                  StatGrid(children: [
                    TimePerProjectCard(stats: stats, projects: projects),
                    TrackedTimeCard(stats: stats, period: selectedPeriod, projects: projects),
                  ]),
                  ActivityHeatmapCard(stats: stats, period: selectedPeriod, projectHashId: _projectHashId, projects: projects),
                ]),
                tab([
                  StatTileRow(tiles: [...periodTotalTiles(l10n, stats.total), ...adherenceTiles(l10n, stats.total)]),
                  StatGrid(children: [
                    PlannedActualProjectCard(stats: stats, projects: projects),
                    PlannedActualTrendCard(stats: stats, period: selectedPeriod),
                  ]),
                  PlanFlowCard(stats: stats, projects: projects),
                  DeviationTableCard(stats: stats, projects: projects),
                ]),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
          ),
        ),
      ),
    );
  }
}
