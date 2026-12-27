import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Number of characters of a join code
const joinCodeLength = 6;

/// Join codes only consist of upper case letters and digits (the server ignores the case)
class _JoinCodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Asks for a join code (e.g. the one shown on another device). Returns null when cancelled
class JoinCodeDialog extends StatefulWidget {
  final String title;
  final String confirmLabel;
  final String? description;

  /// Error of a previous attempt
  final String? errorText;

  const JoinCodeDialog({super.key, required this.title, required this.confirmLabel, this.description, this.errorText});

  @override
  State<JoinCodeDialog> createState() => _JoinCodeDialogState();
}

class _JoinCodeDialogState extends State<JoinCodeDialog> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? get _joinCode => _controller.text.length == joinCodeLength ? _controller.text : null;

  void _submit() {
    final joinCode = _joinCode;
    if (joinCode != null) {
      Navigator.pop(context, joinCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.title),
      // Long descriptions might not fit above the keyboard
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.description != null) ...[
            Text(widget.description!),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.visiblePassword,
            textCapitalization: TextCapitalization.characters,
            autocorrect: false,
            enableSuggestions: false,
            inputFormatters: [_JoinCodeFormatter()],
            maxLength: joinCodeLength,
            decoration: InputDecoration(labelText: l10n.joinCode, errorText: widget.errorText, errorMaxLines: 3),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _joinCode == null ? null : _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}
