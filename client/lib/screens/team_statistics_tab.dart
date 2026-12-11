import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/team_statistics_provider.dart';
import '../services/sync_service.dart';
import '../statistics/statistics_period.dart';
import '../statistics/team_statistics.dart';
import '../widgets/statistics/period_selector.dart';
import '../widgets/statistics/stat_container.dart';
import '../widgets/statistics/statistics_sections.dart';
import '../widgets/statistics/team_statistics_sections.dart';

/// Statistics of the team entries of all members (see [TeamStatistics]).
/// Only shown to users that can see the entries of other members (see [TeamState.canViewTeamStatistics]).
class TeamStatisticsTab extends ConsumerStatefulWidget {
  final SyncState syncState;
  final TeamState teamState;

  const TeamStatisticsTab({super.key, required this.syncState, required this.teamState});

  @override
  ConsumerState<TeamStatisticsTab> createState() => _TeamStatisticsTabState();
}

class _TeamStatisticsTabState extends ConsumerState<TeamStatisticsTab> {
  StatisticsPeriod _period = StatisticsPeriod.containing(PeriodType.week, DateTime.now());

  int get _ownUserId => widget.syncState.userId ?? 0;

  /// All members that are shown, ordered by name. Each member keeps its color while the period changes,
  /// as long as the members of the team stay the same.
  List<StatMember> _members(AppLocalizations l10n, TeamStatistics stats) {
    final info = ref.watch(teamInfoProvider).asData?.value;
    final labels = <int, String>{
      _ownUserId: l10n.teamMemberSelf(widget.teamState.userLabel ?? ''),
      for (final member in info?.members ?? const <TeamMember>[])
        if (member.userId != _ownUserId) member.userId: member.userLabel,
    };
    // E.g. former members, whose team recordings are kept
    for (final userId in stats.perMember.keys) {
      labels.putIfAbsent(userId, () => l10n.formerTeamMember);
    }
    final sorted = labels.entries.toList()..sort((a, b) => a.value.toLowerCase().compareTo(b.value.toLowerCase()));
    return [
      for (final (index, entry) in sorted.indexed) (userId: entry.key, label: entry.value, color: memberColor(index)),
    ];
  }

  Widget _sectionTitle(ThemeData theme, String title, [String? subtitle]) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        if (subtitle != null)
          Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projects = ref.watch(allProjectsMapProvider).asData?.value ?? {};
    final statsAsync = ref.watch(teamStatisticsProvider((from: _period.from, to: _period.to)));

    final stats = statsAsync.asData?.value;
    if (stats == null) {
      return Center(
        child: statsAsync.hasError ? Text(l10n.errorPrefix(statsAsync.error.toString())) : const CircularProgressIndicator(),
      );
    }

    final members = _members(l10n, stats);
    final children = <Widget>[
      PeriodSelector(period: _period, onChanged: (period) => setState(() => _period = period)),

      _sectionTitle(theme, l10n.membersAndProjects),
      StatTileRow(tiles: teamTotalTiles(l10n, stats)),
      StatGrid(children: [
        TimePerMemberCard(stats: stats, members: members, projects: projects),
        TimePerProjectCard(stats: stats.total, projects: projects),
      ]),
      MemberProjectFlowCard(stats: stats, members: members, projects: projects),
      MemberProjectTableCard(stats: stats, members: members, projects: projects),

      _sectionTitle(theme, l10n.planVsActual, l10n.teamPlanDescription),
      StatTileRow(tiles: adherenceTiles(l10n, stats.total.total)),
      StatGrid(children: [
        PlannedActualProjectCard(stats: stats.total, projects: projects),
        PlannedActualTrendCard(stats: stats.total, period: _period),
      ]),
      PlanFlowCard(stats: stats.total, projects: projects),
      MemberAdherenceTableCard(stats: stats, members: members),

      ActivityHeatmapCard(projects: projects, team: true),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: 12),
          child,
        ],
      ],
    );
  }
}
