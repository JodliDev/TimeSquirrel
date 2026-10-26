import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/statistics_provider.dart';
import '../widgets/project_dialog.dart';
import '../widgets/statistics/statistics_sections.dart';
import '../widgets/statistics/task_progress_bar.dart';
import '../drawer.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsProvider);
    final allTime = ref.watch(allTimeStatisticsProvider).asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.projects),
      ),
      drawer: const CategoriesDrawer(),
      body: projectsAsync.when(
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
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: projects.length,
            separatorBuilder: (context, index) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final project = projects[index];
              final quickStats = allTime == null ? null : projectQuickStats(allTime, project.id);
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
                        formatHoursMinutes(quickStats.week),
                        formatHoursMinutes(quickStats.total),
                      )),
                    const SizedBox(height: 4),
                    TaskProgressBar(projectId: project.id, color: project.color),
                  ],
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: l10n.editProject,
                  onPressed: () => ProjectDialog.show(
                    context,
                    initialProject: project,
                  ),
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
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => ProjectDialog.show(context),
        icon: const Icon(Icons.add),
        label: Text(l10n.addProject),
      ),
    );
  }
}
