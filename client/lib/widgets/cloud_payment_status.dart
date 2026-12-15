import 'package:material_ui/material_ui.dart';

import '../database/sync_state/sync_states.dart';
import '../l10n/gen_l10n/app_localizations.dart';

/// Text that describes the trial or expiration of [payment], null if the cloud sync is unlocked
String? cloudPaymentStatusText(AppLocalizations l10n, CloudPaymentState payment) {
  if (payment.isExpired()) return l10n.cloudExpired;
  final daysLeft = payment.demoDaysLeft();
  return daysLeft == null ? null : l10n.cloudTrialDaysLeft(daysLeft);
}

/// Shows whether the cloud sync is still in its trial or expired, together with a button that opens the screen for
/// buying it, or that the purchase of the cloud sync is active.
class CloudPaymentCard extends StatelessWidget {
  final CloudPaymentState payment;
  final VoidCallback onUnlock;

  /// Lets the account use the subscription of this device. Null hides the button (e.g. if the account uses it already)
  final VoidCallback? onActivatePurchase;

  const CloudPaymentCard({super.key, required this.payment, required this.onUnlock, this.onActivatePurchase});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final statusText = cloudPaymentStatusText(l10n, payment);
    final isExpired = payment.isExpired();
    final (icon, color) = switch (statusText) {
      null => (Icons.cloud_done, Colors.green),
      _ when isExpired => (Icons.cloud_off, theme.colorScheme.error),
      _ => (Icons.hourglass_top, theme.colorScheme.tertiary),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    statusText ?? l10n.cloudActive,
                    style: theme.textTheme.bodyMedium?.copyWith(color: statusText == null ? null : color),
                  ),
                ),
                if (statusText != null) ...[
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: onUnlock,
                    icon: const Icon(Icons.lock_open),
                    label: Text(l10n.unlock),
                  ),
                ],
              ],
            ),
            if (onActivatePurchase != null && statusText != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  onPressed: onActivatePurchase,
                  icon: const Icon(Icons.workspace_premium_outlined),
                  label: Text(l10n.cloudUsePurchase),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
