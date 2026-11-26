import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/premium_provider.dart';
import '../services/purchase_service.dart';

/// Subscriptions that can be bought for [PurchaseScope]
final purchasePackagesProvider = FutureProvider.family<List<PurchasePackage>, PurchaseScope>((ref, scope) async {
  // The user ids have to be set before
  await ref.watch(proStatusProvider.future);
  return ref.watch(purchaseBackendProvider).loadPackages(scope);
});

/// Runs purchase related actions while disabling further input. Errors are shown in a snackbar.
mixin PurchaseActionMixin<T extends StatefulWidget> on State<T> {
  bool isBusy = false;

  Future<void> runPurchaseAction(Future<void> Function() action) async {
    setState(() => isBusy = true);
    try {
      await action();
    } on PurchaseCancelledException {
      // Nothing to do
    } catch (e) {
      if (mounted) {
        final message = e is PlatformException ? e.message ?? e.code : errorMessage(e);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }
}

/// Banner with [icon] and [text] above the content of a purchase screen
class PurchaseNote extends StatelessWidget {
  final IconData icon;
  final String text;

  /// Shows the note in the error colors instead of the tertiary colors
  final bool isError;

  const PurchaseNote({super.key, required this.icon, required this.text, this.isError = false});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final background = isError ? colorScheme.errorContainer : colorScheme.tertiaryContainer;
    final foreground = isError ? colorScheme.onErrorContainer : colorScheme.onTertiaryContainer;
    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(icon, color: foreground),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: TextStyle(color: foreground))),
          ],
        ),
      ),
    );
  }
}

/// The subscriptions of [scope] with their prices and savings. [onPurchase] is null while purchasing is disabled.
class PurchasePackageList extends ConsumerWidget {
  final PurchaseScope scope;
  final void Function(PurchasePackage package)? onPurchase;

  const PurchasePackageList({super.key, required this.scope, required this.onPurchase});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final backend = ref.watch(purchaseBackendProvider);
    final packages = ref.watch(purchasePackagesProvider(scope));
    final onPurchase = this.onPurchase;
    final children = switch (packages) {
      AsyncValue(hasValue: false, isLoading: true) => [const Center(child: CircularProgressIndicator())],
      AsyncValue(:final error?) => [Text(errorMessage(error), style: TextStyle(color: Theme.of(context).colorScheme.error))],
      AsyncValue(:final value) when value == null || value.isEmpty => [Text(l10n.proNoPackages)],
      AsyncValue(value: final value!) => [
          for (final package in value)
            PurchasePackageTile(
              package: package,
              saving: savingPercent(package, value.where((p) => p.period == PurchasePeriod.monthly).firstOrNull),
              onTap: onPurchase == null ? null : () => onPurchase(package),
            ),
          if (!backend.showsPrices) ...[
            const SizedBox(height: 8),
            Text(l10n.proBuyInBrowser, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class PurchasePackageTile extends StatelessWidget {
  final PurchasePackage package;
  final int? saving;
  final VoidCallback? onTap;

  const PurchasePackageTile({super.key, required this.package, required this.saving, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final title = switch (package.period) {
      PurchasePeriod.yearly => l10n.proYearly,
      PurchasePeriod.sixMonths => l10n.proSixMonths,
      PurchasePeriod.monthly => l10n.proMonthly,
    };
    final saving = this.saving;
    final priceString = package.priceString;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        enabled: onTap != null,
        onTap: onTap,
        title: Text(title),
        subtitle: priceString == null ? null : Text(priceString),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (saving != null)
              Chip(
                label: Text(l10n.proSave(saving)),
                labelStyle: TextStyle(color: colorScheme.onPrimaryContainer, fontWeight: FontWeight.bold),
                backgroundColor: colorScheme.primaryContainer,
                side: BorderSide.none,
              ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

/// Shown instead of the subscriptions when the subscription of [scope] is active
class ActivePurchaseCard extends ConsumerWidget {
  final PurchaseScope scope;
  final IconData icon;
  final String text;

  const ActivePurchaseCard({super.key, required this.scope, required this.icon, required this.text});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final backend = ref.watch(purchaseBackendProvider);
    final appUserId = backend.appUserId(scope);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary, size: 32),
                const SizedBox(width: 12),
                Expanded(child: Text(text, style: theme.textTheme.titleMedium)),
              ],
            ),
            if (backend.showsAppUserId && appUserId != null) ...[
              const SizedBox(height: 16),
              SelectableText(l10n.proAppUserId(appUserId), style: theme.textTheme.bodyLarge),
              const SizedBox(height: 4),
              Text(l10n.proAppUserIdDescription, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Centered [text] with an optional [action] below
class CenteredMessage extends StatelessWidget {
  final String text;
  final Widget? action;

  const CenteredMessage(this.text, {super.key, this.action});

  @override
  Widget build(BuildContext context) {
    final action = this.action;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (action != null) ...[const SizedBox(height: 16), action],
          ],
        ),
      ),
    );
  }
}
