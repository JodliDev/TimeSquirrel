import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/projects_provider.dart';
import '../../widgets/project_dialog.dart';
import '../home/drawer.dart';

class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsProvider);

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
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: project.color,
                  radius: 14,
                ),
                title: Text(
                  project.name,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => ProjectDialog.show(
                  context,
                  initialProject: project,
                ),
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
