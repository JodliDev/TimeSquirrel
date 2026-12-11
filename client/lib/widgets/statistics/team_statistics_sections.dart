import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../statistics/statistics.dart';
import '../../statistics/team_statistics.dart';
import 'duration_charts.dart';
import 'sankey_chart.dart';
import 'stat_container.dart';
import 'stat_table.dart';

/// A team member as shown in the team statistics.
typedef StatMember = ({int userId, String label, Color color});

/// Colors of the members in charts, assigned in the order of the members.
const List<Color> _memberColors = [
  Color(0xFF4E79A7),
  Color(0xFFF28E2B),
  Color(0xFF59A14F),
  Color(0xFFB07AA1),
  Color(0xFFE15759),
  Color(0xFF76B7B2),
  Color(0xFFEDC948),
  Color(0xFF9C755F),
  Color(0xFFFF9DA7),
  Color(0xFFBAB0AC),
];

Color memberColor(int index) => _memberColors[index % _memberColors.length];

/// Projects with recorded time in [stats], with the most recorded time first. Projects that do not exist (yet) are skipped.
List<Project> _recordedProjects(Statistics stats, Map<String, Project> projects) {
  final entries = stats.byProject.entries.where((entry) => entry.value.recorded > Duration.zero).toList()
    ..sort((a, b) => b.value.recorded.compareTo(a.value.recorded));
  return [
    for (final entry in entries)
      if (projects[entry.key] case final project?) project,
  ];
}

/// Recorded and planned time of the whole team, plan adherence and the number of members that tracked time.
List<StatTile> teamTotalTiles(AppLocalizations l10n, TeamStatistics stats) {
  final total = stats.total.total;
  return [
    StatTile(label: l10n.tracked, value: formatHours(l10n, total.recorded), icon: Icons.timer_outlined),
    StatTile(label: l10n.planned, value: formatHours(l10n, total.planned), icon: Icons.event_outlined),
    StatTile(
      label: l10n.activeMembers,
      value: stats.activeMembers.length.toString(),
      description: l10n.activeMembersDescription,
      icon: Icons.groups_outlined,
    ),
  ];
}

/// Stacked bars of the recorded time of each member per project.
class TimePerMemberCard extends StatelessWidget {
  final TeamStatistics stats;
  final List<StatMember> members;
  final Map<String, Project> projects;

  const TimePerMemberCard({super.key, required this.stats, required this.members, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recordedProjects = _recordedProjects(stats.total, projects);
    return StatCard(
      title: l10n.timePerMember,
      child: DurationBarChart(
        groups: [
          for (final member in members)
            BarGroup(member.label, [
              [
                for (final project in recordedProjects)
                  (
                    color: project.color,
                    duration: stats.recordedBy(member.userId, stats.from, stats.to, project.syncIdHash),
                    label: project.name,
                  ),
              ],
            ]),
        ],
        legend: [for (final project in recordedProjects) (color: project.color, label: project.name)],
      ),
    );
  }
}

/// Table of the recorded time of each member (rows) per project (columns).
class MemberProjectTableCard extends StatelessWidget {
  final TeamStatistics stats;
  final List<StatMember> members;
  final Map<String, Project> projects;

  const MemberProjectTableCard({super.key, required this.stats, required this.members, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recordedProjects = _recordedProjects(stats.total, projects);
    String hours(Duration duration) => duration == Duration.zero ? '–' : formatHours(l10n, duration);

    return StatCard(
      title: l10n.timePerMemberAndProject,
      child: recordedProjects.isEmpty
          ? const NoStatData()
          : StatTable(
              columns: [l10n.teamMember, for (final project in recordedProjects) project.name, l10n.total],
              rows: [
                for (final member in members)
                  StatTableRow(
                    label: member.label,
                    color: member.color,
                    cells: [
                      for (final project in recordedProjects)
                        hours(stats.recordedBy(member.userId, stats.from, stats.to, project.syncIdHash)),
                      hours(stats.recordedBy(member.userId, stats.from, stats.to)),
                    ],
                  ),
              ],
              footer: StatTableRow(
                label: l10n.total,
                cells: [
                  for (final project in recordedProjects) hours(stats.total.byProject[project.syncIdHash]!.recorded),
                  hours(stats.total.total.recorded),
                ],
              ),
            ),
    );
  }
}

/// Sankey chart of how the recorded time of each member is spread over the projects.
class MemberProjectFlowCard extends StatelessWidget {
  final TeamStatistics stats;
  final List<StatMember> members;
  final Map<String, Project> projects;

  const MemberProjectFlowCard({super.key, required this.stats, required this.members, required this.projects});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final recordedProjects = _recordedProjects(stats.total, projects);
    return StatCard(
      title: l10n.memberProjectFlow,
      subtitle: l10n.memberProjectFlowDescription,
      child: SankeyChart(
        leftTitle: l10n.teamMembers,
        rightTitle: l10n.projects,
        left: [for (final member in members) (id: member.userId, label: member.label, color: member.color)],
        right: [for (final project in recordedProjects) (id: project.syncIdHash, label: project.name, color: project.color)],
        links: [
          for (final member in members)
            for (final project in recordedProjects)
              (
                from: member.userId,
                to: project.syncIdHash,
                value: stats.recordedBy(member.userId, stats.from, stats.to, project.syncIdHash),
              ),
        ],
      ),
    );
  }
}

/// Table of how much of the recorded time of each member lies within the team timeblocks.
class MemberAdherenceTableCard extends StatelessWidget {
  final TeamStatistics stats;
  final List<StatMember> members;

  const MemberAdherenceTableCard({super.key, required this.stats, required this.members});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    StatTableRow row(String label, Color? color, StatTimes times) => StatTableRow(
      label: label,
      color: color,
      cells: [
        formatHours(l10n, times.recorded),
        formatHours(l10n, times.matched),
        formatPercent(times.adherence),
        formatPercent(times.unplannedShare),
      ],
    );

    return StatCard(
      title: l10n.planAdherencePerMember,
      subtitle: l10n.planAdherencePerMemberDescription,
      child: stats.total.total.planned == Duration.zero && stats.total.total.recorded == Duration.zero
          ? const NoStatData()
          : StatTable(
              columns: [l10n.teamMember, l10n.tracked, l10n.trackedAsPlanned, l10n.planAdherence, l10n.unplannedTime],
              rows: [
                for (final member in members)
                  row(member.label, member.color, stats.perMember[member.userId]?.total ?? StatTimes()),
              ],
            ),
    );
  }
}

/// List of the team recordings that are running right now.
class RunningRecordingsCard extends StatelessWidget {
  final List<Recording> recordings;
  final Map<int, StatMember> members;
  final Map<String, Project> projects;
  final int ownUserId;

  const RunningRecordingsCard({
    super.key,
    required this.recordings,
    required this.members,
    required this.projects,
    required this.ownUserId,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final timeFormat = DateFormat.Hm();
    return StatCard(
      title: l10n.workingNow,
      child: recordings.isEmpty
          ? Text(l10n.nobodyWorkingNow, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant))
          : Column(
              children: [
                for (final recording in recordings)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: CircleAvatar(
                      radius: 6,
                      backgroundColor: projects[recording.projectHashId]?.color ?? theme.colorScheme.outline,
                    ),
                    title: Text(members[memberOf(recording, ownUserId)]?.label ?? ''),
                    subtitle: Text([
                      projects[recording.projectHashId]?.name ?? '',
                      if (recording.description?.isNotEmpty ?? false) recording.description!,
                    ].join(' · ')),
                    trailing: Text(l10n.runningSince(timeFormat.format(recording.startDateTime))),
                  ),
              ],
            ),
    );
  }
}
