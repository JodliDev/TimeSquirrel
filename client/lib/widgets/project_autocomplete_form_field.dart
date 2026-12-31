import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/sync_service_provider.dart';
import 'project_dialog.dart';

/// Dropdown entries besides the projects (whose entries have the syncIdHash of the project as value).
enum _SpecialEntry {
  /// Selects all projects (only offered if [ProjectAutocompleteFormField.onAllSelected] is set).
  all,
  /// Opens the dialog for creating a new project.
  addNew,
}

/// Visual style of [ProjectAutocompleteFormField].
enum ProjectFieldDesign {
  /// Styled like the other dropdowns of the app (see [DropdownMenuThemeData]).
  dropdown,
  /// Styled like a regular text field.
  textfield,
}

/// Dropdown that filters the existing projects while typing.
/// Pressing Enter selects the first suggestion.
/// The last entry always offers to create a new project.
/// If [tiny] is set, only a small icon button is shown, which opens
/// a dropdown window next to it containing the field.
/// If [onAllSelected] is set, the first entry selects all projects (shown while [value] is null)
/// and selecting no project is valid.
class ProjectAutocompleteFormField extends ConsumerStatefulWidget {
  /// syncIdHash of the selected project
  final String? value;
  final ValueChanged<Project>? onChanged;
  final VoidCallback? onAllSelected;
  final bool tiny;
  final ProjectFieldDesign design;
  /// Fixed width of the field. If null, the field fills the available width.
  final double? width;

  /// If set, only team projects that entries of this table can be added to are offered (see [TeamState.canCreate]).
  /// The selected project is always offered.
  final String? createTable;

  const ProjectAutocompleteFormField({
    super.key,
    this.value,
    this.onChanged,
    this.onAllSelected,
    this.tiny = false,
    this.design = ProjectFieldDesign.dropdown,
    this.width,
    this.createTable,
  });

  @override
  ConsumerState<ProjectAutocompleteFormField> createState() => _ProjectAutocompleteFormFieldState();
}

class _ProjectAutocompleteFormFieldState extends ConsumerState<ProjectAutocompleteFormField> {
  final _controller = TextEditingController();
  /// Has focus while anything in the dropdown has focus. It is not passed to the DropdownMenu itself: the menu would
  /// make its text field read-only for good if it is built while a parent excludes focus (e.g. a hidden tab)
  final _focusNode = FocusNode();
  bool _hadFocus = false;
  final _menuController = MenuController();
  /// Dropdown window containing the field (only used if [ProjectAutocompleteFormField.tiny] is set)
  final _dropdownController = OverlayPortalController();

  /// Text the user typed before an entry was selected
  /// (selecting replaces the text of [_controller]).
  String _query = '';

  bool get _allowAll => widget.onAllSelected != null;

  /// The offered projects (see [ProjectAutocompleteFormField.createTable]), updated with the dropdown
  List<Project> _projects = [];

  /// Values of the providers the last time [_projects] was updated
  List<Project>? _allProjects;
  TeamState? _team;

  Project? _selectedProject;

  Object? get _selection => widget.value ?? (_allowAll ? _SpecialEntry.all : null);

  /// Text shown in the field while the user is not typing.
  String get _selectionLabel =>
      _selectedProject?.name ?? (_allowAll ? AppLocalizations.of(context)!.allProjects : '');

  /// True as long as the user did not start typing.
  bool get _showAll => _query.isEmpty || _query == _selectionLabel;

  bool _dropdownNeedsRebuild = true;
  Widget? _dropdown;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    // Also called when the focus moves within the dropdown
    if (_focusNode.hasFocus == _hadFocus) return;
    _hadFocus = _focusNode.hasFocus;
    if (!_hadFocus) {
      _resetText();
      return;
    }
    // Afterwards, as the tap that focused the field also places the cursor
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNode.hasFocus) _selectText();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(covariant ProjectAutocompleteFormField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // DropdownMenu only updates the text if the new value is one of its entries
    // (a new project may not have been loaded yet)
    if (oldWidget.value != widget.value) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resetText();
      });
    }

    if (widget.onAllSelected != oldWidget.onAllSelected
        || widget.value != oldWidget.value
        || widget.width != oldWidget.width
        || widget.design != oldWidget.design
        || widget.createTable != oldWidget.createTable
    ) {
      _dropdownNeedsRebuild = true;
    }
  }

  /// Filters [_allProjects] (see [ProjectAutocompleteFormField.createTable]) and sorts them by name
  void _updateProjects() {
    final createTable = widget.createTable;
    _projects = (_allProjects ?? const <Project>[])
        .where((p) => createTable == null || !p.isTeam || p.syncIdHash == widget.value || (_team?.canCreate(createTable) ?? false))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    _selectedProject = _projects.where((p) => p.syncIdHash == widget.value).firstOrNull;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Shows the label of the selection in the field.
  void _resetText() {
    _query = '';
    final label = _selectionLabel;
    if (_controller.text != label) _controller.text = label;
  }

  /// Marks the whole text, so typing replaces it
  void _selectText() {
    _controller.selection = TextSelection(baseOffset: 0, extentOffset: _controller.text.length);
  }

  void _openDropdown() {
    _dropdownController.show();
    // The field (and the anchor of its menu) is only built in the next frame
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_dropdownController.isShowing) return;
      _focusNode.descendants
          .where((node) => node.context?.findAncestorWidgetOfExactType<EditableText>() != null)
          .firstOrNull
          ?.requestFocus();
      _menuController.open();
    });
  }

  void _closeDropdown() {
    _focusNode.unfocus();
    if (_dropdownController.isShowing) _dropdownController.hide();
  }

  List<DropdownMenuEntry<Object>> _filterEntries(List<DropdownMenuEntry<Object>> entries, String filter) {
    _query = filter.trim();
    if (_showAll) return entries;
    final query = _query.toLowerCase();
    return entries.where((e) => e.value is! String || e.label.toLowerCase().contains(query)).toList();
  }

  Future<void> _onSelected(Object? option) async {
    switch (option) {
      case String id:
        final project = _projects.where((p) => p.syncIdHash == id).firstOrNull;
        if (project != null) widget.onChanged?.call(project);
      case _SpecialEntry.all:
        widget.onAllSelected?.call();
      case _SpecialEntry.addNew:
        final newProject = await ProjectDialog.show(context, initialName: _showAll ? null : _query);
        if (!mounted) return;
        if (newProject != null) widget.onChanged?.call(newProject);
        _resetText();
    }
    _closeDropdown();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // The providers keep their values until the database changes, so the parent rebuilding (e.g. every second while
    // recording) does not rebuild the dropdown
    final allProjects = ref.watch(allProjectsProvider).asData?.value;
    final team = ref.watch(teamStateProvider).value;
    if (!identical(allProjects, _allProjects) || !identical(team, _team)) {
      _allProjects = allProjects;
      _team = team;
      _dropdownNeedsRebuild = true;
      // The selected project may not have been loaded yet when [widget.value] was set
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_focusNode.hasFocus) _resetText();
      });
    }
    if (_dropdownNeedsRebuild) _updateProjects();

    final field = FormField<String>(
      validator: (_) => widget.value == null && !_allowAll ? l10n.pleaseSelectProject : null,
      builder: (state) => _buildDropdown(context, l10n),
    );
    if (!widget.tiny) return field;

    final dropdownWidth = widget.width?.toDouble() ?? 300;
    return OverlayPortal.overlayChildLayoutBuilder(
      controller: _dropdownController,
      overlayChildBuilder: (context, info) {
        final iconRect = MatrixUtils.transformRect(info.childPaintTransform, Offset.zero & info.childSize);
        // Right-aligned with the icon, but kept inside the overlay
        final left = (iconRect.right - dropdownWidth)
            .clamp(0.0, max(0.0, info.overlaySize.width - dropdownWidth)).toDouble();
        return Positioned.fill(
          child: Stack(
            children: [
              // Closes the window when tapping outside.
              // The menu of the DropdownMenu lies above it, so taps on its entries do not reach it
              // (a TapRegion would count them as outside and close the window before the entry is selected).
              Positioned.fill(
                child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _closeDropdown),
              ),
              Positioned(
                top: iconRect.bottom,
                left: left,
                width: dropdownWidth,
                child: field
              ),
            ],
          ),
        );
      },
      child: IconButton(
        icon: Icon(Icons.work, color: _selectedProject?.color),
        iconSize: 20,
        padding: EdgeInsets.zero,
        tooltip: l10n.selectProject,
        style: IconButton.styleFrom(
          minimumSize: const Size(32, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        onPressed: _openDropdown,
      ),
    );
  }

  static Widget _dot(Color color) => CircleAvatar(backgroundColor: color, radius: 8);

  List<DropdownMenuEntry<Object>> _buildEntries(AppLocalizations l10n) => [
    if (_allowAll)
      DropdownMenuEntry(
        value: _SpecialEntry.all,
        label: l10n.allProjects,
        leadingIcon: const Icon(Icons.filter_list, size: 18),
      ),
    for (final project in _projects)
      DropdownMenuEntry(value: project.syncIdHash, label: project.name, leadingIcon: _dot(project.color)),
    DropdownMenuEntry(
      value: _SpecialEntry.addNew,
      label: l10n.addNewProject,
      leadingIcon: const Icon(Icons.add, size: 18),
    ),
  ];

  /// DropdownMenu scrolls its menu to the highlighted entry whenever it is built, and resets its menu
  /// (scroll position, filter, highlight) when its entries change. So the same widget instance is returned
  /// (which Flutter does not rebuild) as long as its inputs are unchanged,
  /// e.g. when a parent rebuilds (like the home screen does every second while recording).
  Widget _buildDropdown(BuildContext context, AppLocalizations l10n) {
    if (_dropdown != null && !_dropdownNeedsRebuild) return _dropdown!;
    return _dropdown = _createDropdown(context, l10n);
  }

  Widget _createDropdown(BuildContext context, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final selectedColor = _selectedProject?.color;
    final isTextField = widget.design == ProjectFieldDesign.textfield;

    _dropdownNeedsRebuild = false;

    return Focus(
      focusNode: _focusNode,
      canRequestFocus: false,
      skipTraversal: true,
      child: DropdownMenu<Object>(
        controller: _controller,
        menuController: _menuController,
        width: widget.width,
        expandedInsets: widget.width == null ? EdgeInsets.zero : null,
        menuHeight: 250,
        requestFocusOnTap: true,
        enableFilter: true,
        filterCallback: _filterEntries,
        initialSelection: _selection,
        onSelected: _onSelected,
        // The text field design ignores the dropdown theme and uses the regular text field styling
        inputDecorationTheme: isTextField ? theme.inputDecorationTheme : null,
        decorationBuilder: (context, controller) => InputDecoration(
          // As a filter, the field shows "All projects" instead of being empty, so it needs no label
          label: _allowAll ? null : Text(l10n.project),
          hintText: l10n.selectProject,
          prefixIconConstraints: BoxConstraints(minWidth: 30),
          prefixIcon: selectedColor == null
              ? Icon(Icons.work)
              : Center(widthFactor: 1, child: _dot(selectedColor)),
        ),
        textStyle: isTextField ? theme.textTheme.bodyLarge : null,
        showTrailingIcon: !isTextField,
        dropdownMenuEntries: _buildEntries(l10n),
      ),
    );
  }
}
