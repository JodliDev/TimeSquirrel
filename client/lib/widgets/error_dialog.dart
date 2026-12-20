import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// An action of [showErrorDialog] next to its OK button
class ErrorDialogAction {
  final String label;
  final VoidCallback onPressed;

  const ErrorDialogAction({required this.label, required this.onPressed});
}

/// Shows [message] in a dialog that stays until the user closes it.
/// Use it for errors the user needs to read, and snack bars for confirmations.
Future<void> showErrorDialog(BuildContext context, String message, {ErrorDialogAction? action}) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        content: Text(message),
        actions: [
          if (action != null)
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                action.onPressed();
              },
              child: Text(action.label),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok)),
        ],
      );
    },
  );
}
