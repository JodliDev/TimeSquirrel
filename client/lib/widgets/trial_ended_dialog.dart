import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/pro_provider.dart';
import '../screens/shop_screen.dart';

/// Tells the user that the trial of Pro ended. Shown only once (see [trialEndedDialogProvider]).
class TrialEndedDialog extends StatelessWidget {
  const TrialEndedDialog({super.key});

  /// Shows the dialog and remembers that it was shown. [context] needs a [GoRouter] to open the shop.
  static Future<void> show(BuildContext context, WidgetRef ref) async {
    await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.trialEndedDialogShown, true);
    if (!context.mounted) return;
    final openShop = await showDialog<bool>(context: context, builder: (_) => const TrialEndedDialog());
    if ((openShop ?? false) && context.mounted) {
      context.push(ShopScreen.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      icon: Image.asset('assets/app_icon.png', width: 64, height: 64),
      title: Text(l10n.trialEndedTitle),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Text(l10n.trialEndedText),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.trialEndedDismiss)),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.favorite),
          label: Text(l10n.trialEndedSupport),
        ),
      ],
    );
  }
}
