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
  final ValueChanged<int?>? onChanged;
  final FormFieldValidator<int?>? validator;
  final InputDecoration? decoration;
  final String? fallbackLabel;
  final Color? fallbackColor;
  final bool showAddButton;
  final bool isExpanded;
  final Future<void> Function()? onAddNewProject;

  const ProjectDropdownFormField({
    super.key,
    this.value,
    this.onChanged,
    this.validator,
    this.decoration,
    this.fallbackLabel,
    this.fallbackColor,
    this.showAddButton = true,
    this.isExpanded = true,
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
    final l10n = AppLocalizations.of(context);
    final projectsAsync = ref.watch(allProjectsProvider);
    final projects = projectsAsync.asData?.value ?? [];

    final hasSelectedItem =
        value != null && projects.any((p) => p.id == value);

    final defaultDecoration = InputDecoration(
      labelText: l10n?.project ?? 'Project',
      hintText: l10n?.selectProject ?? 'Select Project',
      prefixIcon: const Icon(Icons.work_outline),
      suffixIcon: showAddButton
          ? IconButton(
              icon: const Icon(Icons.add),
              tooltip: l10n?.addProject ?? 'Add Project',
              onPressed: () => _handleAddNewProject(context),
            )
          : null,
    );

    return DropdownButtonFormField<int?>(
      initialValue: value,
      isExpanded: isExpanded,
      decoration: decoration ?? defaultDecoration,
      validator: validator,
      items: [
        if (value != null && !hasSelectedItem)
          ProjectDropdownEntry(
            value: value,
            color: fallbackColor ?? Colors.grey,
            label: fallbackLabel?.isNotEmpty == true
                ? fallbackLabel!
                : (l10n?.project ?? 'Project'),
          ),
        ...projects.map((p) => ProjectDropdownEntry(
              value: p.id,
              color: p.color,
              label: p.name,
            )),
        if (showAddButton)
          DropdownMenuItem<int?>(
            value: -1,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add, size: 18),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    l10n?.addNewProject ?? 'Add new project...',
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
        } else {
          onChanged?.call(val);
        }
      },
    );
  }
}
