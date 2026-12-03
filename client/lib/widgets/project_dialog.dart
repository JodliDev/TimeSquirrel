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

class ProjectDialog extends ConsumerStatefulWidget {
  final Project? initialProject;
  /// Prefilled name when creating a new project.
  final String? initialName;

  const ProjectDialog({
    super.key,
    this.initialProject,
    this.initialName,
  });

  static Future<Project?> show(
    BuildContext context, {
    Project? initialProject,
    String? initialName,
  }) {
    return showDialog<Project>(
      context: context,
      builder: (context) => ProjectDialog(
        initialProject: initialProject,
        initialName: initialName,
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

  @override
  void initState() {
    super.initState();
    final project = widget.initialProject;
    if (project != null) {
      _nameController = TextEditingController(text: project.name);
      _selectedColor = project.color;
      _defaultPaymentType = project.defaultPaymentType;
      _defaultPayment = project.defaultPayment;
    } else {
      _nameController = TextEditingController(text: widget.initialName);
      _selectedColor = brandOrange;
      _defaultPaymentType = paymentTypeNone;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final projectDb = getProjectDb(ref);
    final db = ref.read(AppDatabase.provider);

    if (widget.initialProject != null) {
      final updated = widget.initialProject!.copyWith(
        name: name,
        color: _selectedColor,
        defaultPaymentType: _defaultPaymentType,
        defaultPayment: Value(_defaultPayment),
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
      );
      final created = await db.projectDao.getProjectById(id);
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    }
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context)!;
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
                l10n.defaultPaymentType,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              PaymentFormField(
                initialValue: (_defaultPaymentType, _defaultPayment),
                onChanged: _onChangedPayment,
              ),
              const SizedBox(height: 16),
              Text(
                l10n.color,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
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
