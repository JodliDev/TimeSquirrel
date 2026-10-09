import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import 'project_dialog.dart';

class ProjectDropdownEntry extends DropdownMenuItem<int?> {
  ProjectDropdownEntry({
    super.key,
    required super.value,
    Color color = Colors.grey,
    String label = '',
  }) : super(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                backgroundColor: color,
                radius: 8,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
}

class ProjectDropdownFormField extends ConsumerWidget {
  final int? value;
  final ValueChanged<int>? onChanged;
  final Future<void> Function()? onAddNewProject;

  const ProjectDropdownFormField({
    super.key,
    this.value,
    this.onChanged,
    this.onAddNewProject,
  });

  Future<void> _handleAddNewProject(BuildContext context) async {
    if (onAddNewProject != null) {
      await onAddNewProject!();
      return;
    }
    final newProject = await ProjectDialog.show(context);
    if (newProject != null) {
      onChanged?.call(newProject.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final projectsAsync = ref.watch(allProjectsProvider);
    final projects = projectsAsync.asData?.value ?? [];

    final decoration = InputDecoration(
      labelText: l10n.project,
      hintText: l10n.selectProject,
      prefixIcon: const Icon(Icons.work_outline),
      suffixIcon: IconButton(
        icon: const Icon(Icons.add),
        tooltip: l10n.addProject,
        onPressed: () => _handleAddNewProject(context),
      ),
    );

    return DropdownButtonFormField<int?>(
      initialValue: projects.any((p) => p.id == value) ? value : null,
      isExpanded: true,
      decoration: decoration,
      validator: (val) {
        if (val == null || val == -1) {
          return l10n.pleaseSelectProject;
        }
        return null;
      },
      items: [
        ...projects.map((p) => ProjectDropdownEntry(
              value: p.id,
              color: p.color,
              label: p.name,
            )),
        DropdownMenuItem<int?>(
          value: -1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  l10n.addNewProject,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ],
      onChanged: (val) {
        if (val == -1) {
          _handleAddNewProject(context);
        } else if(val != null) {
          onChanged?.call(val);
        }
      },
    );
  }
}
