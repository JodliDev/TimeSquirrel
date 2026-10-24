import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/todos_provider.dart';

/// Dialog for creating a new ToDo connected to [owner]
class ToDoDialog extends ConsumerStatefulWidget {
  final ToDoOwner owner;

  const ToDoDialog({
    super.key,
    required this.owner,
  });

  static Future<void> show(BuildContext context, {required ToDoOwner owner}) {
    return showDialog<void>(
      context: context,
      builder: (context) => ToDoDialog(owner: owner),
    );
  }

  @override
  ConsumerState<ToDoDialog> createState() => _ToDoDialogState();
}

class _ToDoDialogState extends ConsumerState<ToDoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    await getToDoLinkDb(ref, widget.owner.type).addToDoForOwner(
      widget.owner.id,
      title: _titleController.text.trim(),
      description: _descriptionController.text.trim(),
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return AlertDialog(
      title: Text(l10n.addToDo),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _titleController,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: l10n.toDoTitle,
                  prefixIcon: const Icon(Icons.title),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return l10n.pleaseEnterTitle;
                  }
                  return null;
                },
                onFieldSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                decoration: InputDecoration(
                  labelText: l10n.toDoDescription,
                  prefixIcon: const Icon(Icons.notes),
                ),
                minLines: 1,
                maxLines: 4,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(l10n.add),
        ),
      ],
    );
  }
}
