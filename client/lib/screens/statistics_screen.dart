import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/premium_feature.dart';

import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../statistics/statistics_period.dart';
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
          bottom: TabBar(
            unselectedLabelColor: Theme.of(context).appBarTheme.foregroundColor?.withValues(alpha: 0.7),
            tabs: [
              Tab(text: l10n.overview),
              Tab(text: l10n.planVsActual),
              Tab(text: l10n.timesheet),
            ],
          ),
          actions: [
            DropdownMenu<int?>(
              initialSelection: _projectId,
              selectOnly: true,
              leadingIcon: _projectId == null
                  ? const Icon(Icons.filter_list, size: 18)
                  : _colorDot(projects[_projectId]?.color),
              dropdownMenuEntries: [
                DropdownMenuEntry(value: null, label: l10n.allProjects, leadingIcon: const Icon(Icons.filter_list, size: 18)),
                for (final project in projects.values)
                  DropdownMenuEntry(value: project.id, label: project.name, leadingIcon: _colorDot(project.color)),
              ],
              onSelected: (projectId) => setState(() => _projectId = projectId),
            ),
          ],
        ),
        drawer: const CategoriesDrawer(),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildStatisticsSelector(projects),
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

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _period.dateRange,
    );
    if (range != null) {
      onPeriodChanged(StatisticsPeriod.custom(range));
    }
  }

  void onPeriodChanged(StatisticsPeriod period) {
    setState(() => _period = period);
  }

  Widget _colorDot(Color? color) => CircleAvatar(backgroundColor: color ?? Colors.grey, radius: 8);

  Widget _buildStatisticsSelector(Map<int, Project> projects) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: PremiumFeature(
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<PeriodType>(
              showSelectedIcon: false,
              // Match the height of the DropdownMenu (56 + density adjustment).
              // Height is controlled via padding because SegmentedButton ignores minimumSize.
              style: SegmentedButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 18 - theme.visualDensity.baseSizeAdjustment.dy / 2,
                ),
              ),
              segments: [
                ButtonSegment(value: PeriodType.week, label: Text(l10n.week)),
                ButtonSegment(value: PeriodType.month, label: Text(l10n.month)),
                ButtonSegment(value: PeriodType.year, label: Text(l10n.year)),
                ButtonSegment(value: PeriodType.custom, label: Text(l10n.custom)),
              ],
              selected: {_period.type},
              onSelectionChanged: (selected) {
                if (selected.first == PeriodType.custom) {
                  _pickCustomRange(context);
                } else {
                  onPeriodChanged(StatisticsPeriod.containing(selected.first, DateTime.now()));
                }
              },
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => onPeriodChanged(_period.shift(-1)),
                ),
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _period.type == PeriodType.custom ? () => _pickCustomRange(context) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: Text(_period.label(), style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => onPeriodChanged(_period.shift(1)),
                ),
                if (!_period.contains(DateTime.now()))
                  IconButton(
                    icon: const Icon(Icons.today),
                    tooltip: l10n.jumpToToday,
                    onPressed: () => onPeriodChanged(StatisticsPeriod.containing(
                      _period.type == PeriodType.custom ? PeriodType.week : _period.type,
                      DateTime.now(),
                    )),
                  ),
              ],
            ),
          ],
        ),
      )
    );
  }
}
