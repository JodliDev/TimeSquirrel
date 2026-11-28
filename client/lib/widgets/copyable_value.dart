import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Shows [label] and a selectable [value] with a button to copy [value] to the clipboard
class CopyableValue extends StatelessWidget {
  final String label;
  final String value;

  const CopyableValue({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.hintColor)),
                SelectableText(value, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 18),
            tooltip: l10n.copy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(SnackBar(content: Text(l10n.copiedToClipboard)));
              }
            },
          ),
        ],
      ),
    );
  }
}
