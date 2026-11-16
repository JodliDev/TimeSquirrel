import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import 'project_dialog.dart';

/// A colored dot followed by a label, used to display a project.
class ProjectLabel extends StatelessWidget {
  final Widget leading;
  final String label;

  ProjectLabel({
    super.key,
    Color color = Colors.grey,
    required this.label,
  }) : leading = CircleAvatar(backgroundColor: color, radius: 8);

  ProjectLabel.icon({
    super.key,
    required IconData icon,
    required this.label,
  }) : leading = SizedBox(width: 16, child: Icon(icon, size: 18));

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        leading,
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class ProjectDropdownEntry extends DropdownMenuItem<int?> {
  ProjectDropdownEntry({
    super.key,
    required super.value,
    Color color = Colors.grey,
    String label = '',
  }) : super(child: ProjectLabel(color: color, label: label));
}

/// Autocomplete option that opens the dialog for creating a new project.
class _AddNewProjectOption {
  const _AddNewProjectOption();
}

/// Text field that suggests existing projects while typing.
/// Pressing Enter selects the first suggestion.
/// The last suggestion always offers to create a new project.
class ProjectAutocompleteFormField extends ConsumerStatefulWidget {
  final int? value;
  final ValueChanged<Project>? onChanged;

  const ProjectAutocompleteFormField({
    super.key,
    this.value,
    this.onChanged,
  });

  @override
  ConsumerState<ProjectAutocompleteFormField> createState() => _ProjectAutocompleteFormFieldState();
}

class _ProjectAutocompleteFormFieldState extends ConsumerState<ProjectAutocompleteFormField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<Project> _projects = [];

  /// Text the user typed before an option was selected
  /// (selecting replaces the text of [_controller]).
  String _query = '';

  Project? get _selectedProject {
    for (final project in _projects) {
      if (project.id == widget.value) return project;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _projects = ref.read(allProjectsProvider).asData?.value ?? [];
    _resetText();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _resetText();
    });
  }

  @override
  void didUpdateWidget(covariant ProjectAutocompleteFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      // Changing the text notifies the surrounding Form, which must not happen during build
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetText();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Shows the name of the selected project in the text field.
  void _resetText() {
    final name = _selectedProject?.name ?? '';
    if (_controller.text != name) _controller.text = name;
  }

  Iterable<Object> _buildOptions(TextEditingValue textValue) {
    _query = textValue.text.trim();
    final query = _query.toLowerCase();
    // Show all projects as long as the user did not start typing
    final showAll = query.isEmpty || _query == _selectedProject?.name;
    return [
      ..._projects.where((p) => showAll || p.name.toLowerCase().contains(query)),
      const _AddNewProjectOption(),
    ];
  }

  Future<void> _onSelected(Object option) async {
    if (option is Project) {
      widget.onChanged?.call(option);
      _focusNode.unfocus();
      return;
    }

    final newProject = await ProjectDialog.show(
      context,
      initialName: _query.isEmpty || _query == _selectedProject?.name ? null : _query,
    );
    if (!mounted) return;
    if (newProject != null) {
      _projects = [..._projects, newProject];
      widget.onChanged?.call(newProject);
    }
    _resetText();
    _focusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    ref.listen(allProjectsProvider, (_, next) {
      setState(() => _projects = next.asData?.value ?? _projects);
      if (!_focusNode.hasFocus) _resetText();
    });
    final selectedProject = _selectedProject;

    return RawAutocomplete<Object>(
      textEditingController: _controller,
      focusNode: _focusNode,
      optionsBuilder: _buildOptions,
      displayStringForOption: (option) => option is Project ? option.name : '',
      onSelected: _onSelected,
      fieldViewBuilder: (context, controller, focusNode, onFieldSubmitted) => TextFormField(
        controller: controller,
        focusNode: focusNode,
        decoration: InputDecoration(
          labelText: l10n.project,
          hintText: l10n.selectProject,
          prefixIcon: selectedProject == null
              ? const Icon(Icons.work_outline)
              : Center(
                  widthFactor: 1,
                  child: CircleAvatar(backgroundColor: selectedProject.color, radius: 8),
                ),
          prefixIconConstraints: const BoxConstraints(minWidth: 48),
        ),
        validator: (_) => widget.value == null ? l10n.pleaseSelectProject : null,
        onFieldSubmitted: (_) => onFieldSubmitted(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 4,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 250),
            child: ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              itemCount: options.length,
              itemBuilder: (context, index) {
                final option = options.elementAt(index);
                final highlighted = AutocompleteHighlightedOption.of(context) == index;
                if (highlighted) {
                  SchedulerBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) Scrollable.ensureVisible(context, alignment: 0.5);
                  });
                }
                return ListTile(
                  dense: true,
                  selected: highlighted,
                  selectedTileColor: Theme.of(context).focusColor,
                  title: option is Project
                      ? ProjectLabel(color: option.color, label: option.name)
                      : ProjectLabel.icon(icon: Icons.add, label: l10n.addNewProject),
                  onTap: () => onSelected(option),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
