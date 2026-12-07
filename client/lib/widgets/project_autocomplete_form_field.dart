import 'dart:math';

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

/// Autocomplete option that opens the dialog for creating a new project.
class _AddNewProjectOption {
  const _AddNewProjectOption();
}

/// Text field that suggests existing projects while typing.
/// Pressing Enter selects the first suggestion.
/// The last suggestion always offers to create a new project.
/// If [tiny] is set, only a small icon button is shown, which opens
/// a dropdown window next to it containing the text field.
class ProjectAutocompleteFormField extends ConsumerStatefulWidget {
  final int? value;
  final ValueChanged<Project>? onChanged;
  final bool tiny;

  const ProjectAutocompleteFormField({
    super.key,
    this.value,
    this.onChanged,
    this.tiny = false,
  });

  @override
  ConsumerState<ProjectAutocompleteFormField> createState() => _ProjectAutocompleteFormFieldState();
}

class _ProjectAutocompleteFormFieldState extends ConsumerState<ProjectAutocompleteFormField> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  List<Project> _projects = [];

  /// Dropdown window containing the text field (only used if [ProjectAutocompleteFormField.tiny] is set)
  final _dropdownController = OverlayPortalController();
  /// Taps inside this group (icon, dropdown and suggestions) do not close the dropdown
  final _dropdownTapGroup = Object();

  /// Text the user typed before an option was selected
  /// (selecting replaces the text of [_controller]).
  String _query = '';

  Project? _selectedProject;

  @override
  void initState() {
    super.initState();
    _projects = ref.read(allProjectsProvider).asData?.value ?? [];
    _selectProject();
    _resetText();
    _focusNode.addListener(() {
      if (!_focusNode.hasFocus) _resetText();
    });
  }

  void _toggleDropdown() {
    if (_dropdownController.isShowing) {
      _closeDropdown();
    } else {
      _dropdownController.show();
      _focusNode.requestFocus();
    }
  }

  void _closeDropdown() {
    if (!widget.tiny || !_dropdownController.isShowing) return;
    _focusNode.unfocus();
    _dropdownController.hide();
  }

  @override
  void didUpdateWidget(covariant ProjectAutocompleteFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      // Changing the text notifies the surrounding Form, which must not happen during build
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetText();
      });
      _selectProject();
    }
  }

  void _selectProject() {
    for (final project in _projects) {
      if (project.id == widget.value) {
        _selectedProject = project;
        return;
      }
    }
    _selectedProject = null;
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
      _closeDropdown();
      return;
    }

    final newProject = await ProjectDialog.show(
      context,
      initialName: _query.isEmpty || _query == _selectedProject?.name ? null : _query,
    );
    if (!mounted) return;
    if (newProject != null) {
      widget.onChanged?.call(newProject);
    }
    _resetText();
    _focusNode.unfocus();
    _closeDropdown();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    ref.listen(allProjectsProvider, (_, next) {
      setState(() {
        _projects = next.asData?.value ?? _projects;
        // The projects may not have been loaded yet when [widget.value] was set
        _selectProject();
      });
      if (!_focusNode.hasFocus) _resetText();
    });
    final selectedProject = _selectedProject;

    if (widget.tiny) {
      const dropdownWidth = 300.0;
      // RawAutocomplete positions its suggestions with OverlayPortal.overlayChildLayoutBuilder,
      // which does not work inside a CompositedTransformFollower. So the dropdown is positioned the same way.
      return OverlayPortal.overlayChildLayoutBuilder(
        controller: _dropdownController,
        overlayChildBuilder: (context, info) {
          final iconRect = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
          // Right-aligned with the icon, but kept inside the overlay
          final left = (iconRect.right - dropdownWidth)
              .clamp(0.0, max(0.0, info.overlaySize.width - dropdownWidth)).toDouble();
          return Positioned(
            top: iconRect.bottom,
            left: left,
            width: dropdownWidth,
            child: TapRegion(
              groupId: _dropdownTapGroup,
              onTapOutside: (_) => _closeDropdown(),
              child: Material(
                elevation: 4,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: _buildAutocomplete(l10n, selectedProject),
                ),
              ),
            ),
          );
        },
        child: TapRegion(
          groupId: _dropdownTapGroup,
          child: IconButton(
            icon: const Icon(Icons.arrow_drop_down),
            iconSize: 20,
            padding: EdgeInsets.zero,
            tooltip: l10n.selectProject,
            style: IconButton.styleFrom(
              minimumSize: const Size(32, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _toggleDropdown,
          ),
        ),
      );
    }

    return _buildAutocomplete(l10n, selectedProject);
  }

  Widget _buildAutocomplete(AppLocalizations l10n, Project? selectedProject) {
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
          prefixIconConstraints: const BoxConstraints(minWidth: 30),
        ),
        validator: (_) => widget.value == null ? l10n.pleaseSelectProject : null,
        onFieldSubmitted: (_) => onFieldSubmitted(),
      ),
      optionsViewBuilder: (context, onSelected, options) => TapRegion(
        groupId: _dropdownTapGroup,
        child: Align(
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
      ),
    );
  }
}
