import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/statistics_provider.dart';
import '../widgets/project_dialog.dart';
import '../widgets/share_dialog.dart';
import '../widgets/statistics/statistics_sections.dart';
import '../widgets/statistics/task_progress_bar.dart';
import '../drawer.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.projects),
      ),
      drawer: const CategoriesDrawer(),
      // Team projects are shown in the TeamScreen
      body: ProjectList(projectsAsync: ref.watch(personalProjectsProvider)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ProjectDialog.show(context),
        icon: const Icon(Icons.add),
        label: Text(l10n.addProject),
      ),
    );
  }
}

/// Lists [projectsAsync] with their quick statistics. Tapping a project opens its details.
class ProjectList extends ConsumerWidget {
  final AsyncValue<List<Project>> projectsAsync;

  const ProjectList({super.key, required this.projectsAsync});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final allTime = ref.watch(allTimeStatisticsProvider).asData?.value;
    final syncState = ref.watch(syncStateProvider).value;

    return projectsAsync.when(
      data: (projects) {
        if (projects.isEmpty) {
          return Center(
            child: Text(
              l10n.noProjectsYet,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.only(top: 8, bottom: 75),
          itemCount: projects.length,
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final project = projects[index];
            final quickStats = allTime == null ? null : projectQuickStats(allTime, project.syncIdHash, firstDayOfWeekOf(context));
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: project.color,
                radius: 14,
              ),
              title: Text(
                project.name,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (quickStats != null)
                    Text(l10n.projectQuickStats(
                      formatDuration(quickStats.week),
                      formatDuration(quickStats.total),
                    )),
                  const SizedBox(height: 4),
                  TaskProgressBar(projectHashId: project.syncIdHash, color: project.color),
                ],
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (ShareDialog.canShare(isTeam: project.isTeam, syncState: syncState))
                    IconButton(
                      icon: const Icon(Icons.share_outlined),
                      tooltip: l10n.shareProject,
                      onPressed: () => ShareDialog.showForProject(context, project),
                    ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: l10n.editProject,
                    onPressed: () => ProjectDialog.show(
                      context,
                      initialProject: project,
                    ),
                  ),
                ],
              ),
              onTap: () => context.push('/projects/${project.id}'),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, stack) => Center(
        child: Text(l10n.errorPrefix(err.toString())),
      ),
    );
  }
}
