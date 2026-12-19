import 'package:material_ui/material_ui.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flex_color_picker/flex_color_picker.dart';

import '../constants.dart';
import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import 'payment_form_field.dart';
import '../theme.dart';
import 'team_permission.dart';

class ProjectDialog extends ConsumerStatefulWidget {
  final Project? initialProject;
  /// Prefilled name when creating a new project.
  final String? initialName;

  /// Whether a new project is created as team project (see [SyncableTable.isTeam])
  final bool isTeam;

  const ProjectDialog({
    super.key,
    this.initialProject,
    this.initialName,
    this.isTeam = false,
  });

  static Future<Project?> show(
    BuildContext context, {
    Project? initialProject,
    String? initialName,
    bool isTeam = false,
  }) {
    return showDialog<Project>(
      context: context,
      builder: (context) => ProjectDialog(
        initialProject: initialProject,
        initialName: initialName,
        isTeam: isTeam,
      ),
    );
  }

  @override
  ConsumerState<ProjectDialog> createState() => _ProjectDialogState();
}

class _ProjectDialogState extends ConsumerState<ProjectDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late Color _selectedColor;
  late String _defaultPaymentType;
  int? _defaultPayment;
  late TextEditingController _autoBreakAfterController;
  late TextEditingController _autoBreakDurationController;

  /// Formats [minutes] as hours, e.g. 6 or 5.5
  static String _formatHours(int? minutes) {
    if (minutes == null) return '';
    final hours = minutes / 60;
    return hours == hours.roundToDouble() ? hours.round().toString() : hours.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '');
  }

  /// The minutes of the hours in [text], or null if it is empty or not a positive number
  static int? _parseHoursAsMinutes(String text) {
    final hours = double.tryParse(text.trim().replaceAll(',', '.'));
    return hours == null || hours <= 0 ? null : (hours * 60).round();
  }

  static int? _parseMinutes(String text) {
    final minutes = int.tryParse(text.trim());
    return minutes == null || minutes <= 0 ? null : minutes;
  }

  @override
  void initState() {
    super.initState();
    final project = widget.initialProject;
    if (project != null) {
      _nameController = TextEditingController(text: project.name);
      _selectedColor = project.color;
      _defaultPaymentType = project.defaultPaymentType;
      _defaultPayment = project.defaultPayment;
      _autoBreakAfterController = TextEditingController(text: _formatHours(project.autoBreakAfter));
      _autoBreakDurationController = TextEditingController(text: project.autoBreakDuration?.toString() ?? '');
    } else {
      _autoBreakAfterController = TextEditingController();
      _autoBreakDurationController = TextEditingController();
      _nameController = TextEditingController(text: widget.initialName);
      _selectedColor = brandOrange;
      _defaultPaymentType = paymentTypeNone;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _autoBreakAfterController.dispose();
    _autoBreakDurationController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    // Both fields are empty if there is no automatic break (otherwise the validators ensure both are set)
    final autoBreakAfter = _parseHoursAsMinutes(_autoBreakAfterController.text);
    final autoBreakDuration = _parseMinutes(_autoBreakDurationController.text);
    final projectDb = getProjectDb(ref);
    final db = ref.read(AppDatabase.provider);

    final initialProject = widget.initialProject;
    if (initialProject != null && !await ensureCanEdit(context, ref, table: projectsTable, isTeam: initialProject.isTeam, userId: initialProject.userId)) {
      return;
    }
    if (initialProject == null && widget.isTeam) {
      final team = await ref.read(AppDatabase.provider).teamStates.getTeamState();
      if (!team.canCreate(projectsTable)) {
        // The button is hidden without the permission, which could have been removed in the meantime
        if (mounted) Navigator.of(context).pop();
        return;
      }
    }
    if (initialProject != null) {
      final updated = initialProject.copyWith(
        name: name,
        color: _selectedColor,
        defaultPaymentType: _defaultPaymentType,
        defaultPayment: Value(_defaultPayment),
        autoBreakAfter: Value(autoBreakAfter),
        autoBreakDuration: Value(autoBreakDuration),
      );
      await projectDb.updateProject(updated);
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } else {
      final id = await projectDb.addProject(
        name: name,
        color: _selectedColor,
        defaultPaymentType: _defaultPaymentType,
        defaultPayment: _defaultPayment,
        autoBreakAfter: autoBreakAfter,
        autoBreakDuration: autoBreakDuration,
        isTeam: widget.isTeam,
      );
      final created = await db.projectDao.getProjectById(id);
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
    final project = widget.initialProject!;
    if (!await ensureCanEdit(context, ref, table: projectsTable, isTeam: project.isTeam, userId: project.userId) || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteProject),
        content: Text(l10n.deleteProjectConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && widget.initialProject != null) {
      await getProjectDb(ref)
          .deleteEntry(widget.initialProject!.id);
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  /// Both fields of the automatic break are either empty or positive numbers
  static String? _validateAutoBreak(AppLocalizations l10n, String value, String otherValue, int? Function(String) parse) {
    if (value.trim().isEmpty && otherValue.trim().isEmpty) return null;
    return parse(value) == null ? l10n.invalidPositiveNumber : null;
  }

  void _onChangedPayment(String type, int? payment) {
    _defaultPaymentType = type;
    _defaultPayment = payment;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEditing = widget.initialProject != null;

    return AlertDialog(
      title: Text(isEditing ? l10n.editProject : l10n.addProject),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: l10n.projectName,
                  hintText: l10n.projectNameHint,
                  prefixIcon: Icon(Icons.work_outline, color: _selectedColor,),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return l10n.pleaseEnterProjectName;
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text(
                l10n.color,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              ColorPicker(
                color: _selectedColor,
                onColorChanged: (color) {
                  setState(() {
                    _selectedColor = color;
                  });
                },
                enableShadesSelection: false,
                pickersEnabled: {
                  ColorPickerType.wheel: true,
                  ColorPickerType.accent: false,
                  ColorPickerType.primary: false
                },
              ),
              const SizedBox(height: 16),
              Text(
                l10n.defaultPaymentType,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              PaymentFormField(
                initialValue: (_defaultPaymentType, _defaultPayment),
                onChanged: _onChangedPayment,
              ),
              const SizedBox(height: 16),
              Row(
                spacing: 4,
                children: [
                  Text(
                    l10n.autoBreak,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  // A text would widen the dialog to its maximum width
                  Tooltip(
                    message: l10n.autoBreakExplanation,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Icon(Icons.info_outline, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _autoBreakAfterController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                          labelText: l10n.autoBreakAfterHours,
                          helperText: l10n.inHours
                      ),
                      validator: (value) => _validateAutoBreak(l10n, value!, _autoBreakDurationController.text, _parseHoursAsMinutes),
                    ),
                  ),
                  Expanded(
                    child: TextFormField(
                      controller: _autoBreakDurationController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                          labelText: l10n.autoBreakDurationMinutes,
                          helperText: l10n.inMinutes
                      ),
                      validator: (value) => _validateAutoBreak(l10n, value!, _autoBreakAfterController.text, _parseMinutes),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (isEditing)
          TextButton.icon(
            onPressed: _delete,
            icon: const Icon(Icons.delete, color: Colors.red),
            label: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(isEditing ? l10n.save : l10n.add),
        ),
      ],
    );
  }
}
