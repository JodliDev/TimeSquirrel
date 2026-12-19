import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../providers/sync_service_provider.dart';
import '../widgets/project_dialog.dart';
import '../widgets/share_dialog.dart';
import '../widgets/statistics/stat_container.dart';
import '../widgets/statistics/statistics_sections.dart';
import '../widgets/statistics/task_progress_bar.dart';
import '../widgets/task_list.dart';

/// Statistics and tasks of a single project.
class ProjectDetailScreen extends ConsumerStatefulWidget {
  /// Local id of the project
  final int projectId;

  const ProjectDetailScreen({super.key, required this.projectId});

  @override
  ConsumerState<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends ConsumerState<ProjectDetailScreen> {

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsProvider);
    final project = projectsAsync.asData?.value.where((p) => p.id == widget.projectId).firstOrNull;
    final allTime = ref.watch(allTimeStatisticsProvider).asData?.value;

    if (project == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.project)),
        body: Center(
          child: projectsAsync.isLoading ? const CircularProgressIndicator() : Text(l10n.noProjectsYet),
        ),
      );
    }

    final quickStats = allTime == null ? null : projectQuickStats(allTime, project.syncIdHash, firstDayOfWeekOf(context));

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
          if (ShareDialog.canShare(isTeam: project.isTeam, syncState: ref.watch(syncStateProvider).value))
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: l10n.shareProject,
              onPressed: () => ShareDialog.showForProject(context, project),
            ),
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
            ]),
          const SizedBox(height: 12),
          StatCard(
            title: l10n.tasks,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TaskProgressBar(projectHashId: project.syncIdHash, color: project.color),
                const SizedBox(height: 12),
                TaskList(projectHashId: project.syncIdHash, fontSize: 14),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
