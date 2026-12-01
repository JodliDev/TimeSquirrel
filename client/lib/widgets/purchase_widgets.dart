import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/premium_provider.dart';
import '../services/purchase_service.dart';
import 'copyable_value.dart';

/// Packages that can be bought for [PurchaseScope]
final purchasePackagesProvider = FutureProvider.family<List<PurchasePackage>, PurchaseScope>((ref, scope) async {
  // The user ids have to be set before
  await ref.watch(proStatusProvider.future);
  final backend = ref.watch(purchaseBackendProvider);
  // Opening a purchase screen is the first point where purchases may be checked on some platforms
  if (await backend.allowStatusChecks()) await ref.read(proStatusProvider.notifier).refresh();
  return backend.loadPackages(scope);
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

/// The packages of [scope] with their prices and savings. [onPurchase] is null while purchasing is disabled.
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
              scope: scope,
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
  final PurchaseScope scope;
  final PurchasePackage package;
  final int? saving;
  final VoidCallback? onTap;

  const PurchasePackageTile({super.key, required this.scope, required this.package, required this.saving, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final title = switch (package.period) {
      PurchasePeriod.lifetime when scope == PurchaseScope.device => l10n.proUnlockForPlatform(platformName),
      PurchasePeriod.lifetime => l10n.proLifetime,
      PurchasePeriod.yearly => l10n.proYearly,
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

/// Shown instead of the packages when the purchase of [scope] is active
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
    // Purchases of the sync account are restored by connecting to it again
    final appUserId = scope == PurchaseScope.device ? backend.appUserId(scope) : null;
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
              CopyableValue(label: l10n.proPurchaseId, value: appUserId),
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

/// Asks the user to save [appUserId] after a purchase, on platforms where purchases can only be restored with it
class SaveAppUserIdDialog extends StatelessWidget {
  final String appUserId;

  const SaveAppUserIdDialog({super.key, required this.appUserId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.proSaveAppUserIdTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.proSaveAppUserIdDescription(platformName)),
          const SizedBox(height: 16),
          CopyableValue(label: l10n.proPurchaseId, value: appUserId),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.proAppUserIdSaved)),
      ],
    );
  }
}

/// Asks for the app user id of a previous purchase of this platform. Returns the id (of this platform) or null.
class RestoreAppUserIdDialog extends StatefulWidget {
  const RestoreAppUserIdDialog({super.key});

  @override
  State<RestoreAppUserIdDialog> createState() => _RestoreAppUserIdDialogState();
}

class _RestoreAppUserIdDialogState extends State<RestoreAppUserIdDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _appUserId => _controller.text.trim();

  bool get _isValid => isDeviceAppUserIdOfThisPlatform(_appUserId);

  void _submit() {
    if (_isValid) Navigator.pop(context, _appUserId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.proRestore),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.proRestoreWithAppUserIdDescription(platformName)),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l10n.proPurchaseId,
              errorText: _appUserId.isEmpty || _isValid ? null : l10n.proWrongAppUserId(platformName),
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: _isValid ? _submit : null, child: Text(l10n.proRestore)),
      ],
    );
  }
}
