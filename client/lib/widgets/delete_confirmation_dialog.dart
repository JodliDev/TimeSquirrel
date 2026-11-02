import 'package:flutter/material.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Asks the user to confirm a deletion. Returns true if the user confirmed it.
Future<bool> showDeleteConfirmation(BuildContext context, String title, String message) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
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
  return confirmed == true;
}
