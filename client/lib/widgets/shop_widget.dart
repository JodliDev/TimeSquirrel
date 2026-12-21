import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/pro_provider.dart';
import '../purchases/purchase_values.dart';
import '../services/purchase_service.dart';
import 'purchase_activation.dart';
import 'error_dialog.dart';

/// Everything the shop loads from RevenueCat (see ShopScreen)
class ShopData {
  /// The own app user id, which all purchases are made with
  final String? appUserId;

  /// Active entitlements of all sources (see [PurchaseService.loadActiveEntitlements])
  final List<Entitlement> entitlements;

  /// Whether [appUserId] itself has active entitlements
  final bool ownIsActive;

  /// The packages of each plan (see [PurchaseService.loadAllPackages])
  final Map<PurchaseOption, List<PurchasePackage>> packages;

  const ShopData({this.appUserId, this.entitlements = const [], this.ownIsActive = false, this.packages = const {}});
}

/// Lists the packages of [purchaseOption] from [data] that can be purchased, or a message if they are not needed.
/// Loads nothing but pending purchases by itself. Does not scroll by itself, so it has to be placed in a scrollable.
class ShopWidget extends ConsumerStatefulWidget {
  final PurchaseOption purchaseOption;
  final ShopData data;

  /// Loads [data] again (e.g. after a purchase)
  final Future<void> Function() onReload;

  /// Explains what [purchaseOption] unlocks. Shown above the packages.
  final String? description;

  /// Shown instead of the default thank you message while [purchaseOption] is active
  final String? activeText;

  const ShopWidget({
    super.key,
    required this.purchaseOption,
    required this.data,
    required this.onReload,
    this.description,
    this.activeText,
  });

  /// Purchases can be restored by entering the own app user id of a previous installation (only for
  /// [PurchaseOption.device], since the own app user id is the same for all plans)
  static bool restoresViaDialog(PurchaseOption option) => option == PurchaseOption.device;

  @override
  ConsumerState<ShopWidget> createState() => _ShopWidgetState();
}

class _ShopWidgetState extends ConsumerState<ShopWidget> {
  late final AppLifecycleListener _lifecycleListener;

  bool _isBusy = false;

  /// The plan of a purchase that was started but is not finished yet
  PurchaseOption? _pendingOption;

  PurchaseService get _service => ref.read(purchaseServiceProvider);

  Entitlement? get _ownEntitlement => widget.data.entitlements
      .where((entitlement) => entitlement.identifier == widget.purchaseOption.entitlement)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _resume);
    _resume();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  /// Checks whether a pending purchase (e.g. via a web purchase link) was finished in the meantime
  Future<void> _resume() async {
    if (!_service.purchasesSupported) return;
    final result = await _service.resumePurchase();
    if (!mounted) return;
    final isPending = result.state == ResumeState.pending || result.state == ResumeState.failed;
    setState(() => _pendingOption = isPending ? result.purchase!.option : null);
    switch (result.state) {
      case ResumeState.finished:
        await _onPurchaseFinished(result.purchase!.option, result.purchase!.appUserId);
      case ResumeState.expired:
        _showMessage(AppLocalizations.of(context)!.shopPurchaseExpired);
      case ResumeState.none:
      case ResumeState.pending:
      case ResumeState.failed:
        break;
    }
  }

  Future<void> _onPurchaseFinished(PurchaseOption option, String appUserId) async {
    ref.invalidate(proBoughtStatusProvider);
    await widget.onReload();
    if (mounted && !_service.canRestore && ShopWidget.restoresViaDialog(option)) {
      await _showSaveAppUserIdDialog(appUserId);
    }
    if (mounted) await offerPurchaseActivation(context, ref);
  }

  Future<void> _purchase(PurchasePackage package) async {
    final option = widget.purchaseOption;
    setState(() => _isBusy = true);
    try {
      final outcome = await _service.purchase(option, package);
      if (!mounted) return;
      setState(() => _pendingOption = outcome == PurchaseOutcome.pending ? option : null);
      if (outcome == PurchaseOutcome.finished) {
        await _onPurchaseFinished(option, widget.data.appUserId!);
      }
    } catch (e) {
      if (mounted) showErrorDialog(context, AppLocalizations.of(context)!.shopPurchaseFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Restores the purchases via the store
  Future<void> _restore() async {
    setState(() => _isBusy = true);
    try {
      final restored = await _service.restore();
      ref.invalidate(proBoughtStatusProvider);
      await widget.onReload();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showMessage(restored ? l10n.shopRestored : l10n.shopNothingToRestore);
      if (restored) await offerPurchaseActivation(context, ref);
    } catch (e) {
      if (mounted) showErrorDialog(context, AppLocalizations.of(context)!.shopRestoreFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Restores the purchases by replacing the app user id with one entered by the user
  Future<void> _restoreViaDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final appUserId = await showDialog<String>(context: context, builder: (_) => const _RestoreDialog());
    if (appUserId == null || appUserId.isEmpty || !mounted) return;

    if (!_service.isValidOwnAppUserId(appUserId)) {
      showErrorDialog(context, l10n.shopInvalidPurchaseId);
      return;
    }
    if (appUserId != widget.data.appUserId && widget.data.ownIsActive && !await _confirmReplaceActive()) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      // Only saves appUserId if it has entitlements
      final entitlements = await _service.replaceOwnAppUserId(appUserId);
      ref.invalidate(proBoughtStatusProvider);
      await widget.onReload();
      if (!mounted) return;
      _showMessage(entitlements.isEmpty ? l10n.shopNothingToRestore : l10n.shopRestored);
      if (entitlements.isNotEmpty) await offerPurchaseActivation(context, ref);
    } catch (e) {
      if (mounted) showErrorDialog(context, l10n.shopRestoreFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool> _confirmReplaceActive() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.shopReplaceActiveTitle),
          content: Text(l10n.shopReplaceActiveDescription),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.restore)),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Future<void> _showSaveAppUserIdDialog(String appUserId) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.shopSaveIdTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.shopSaveIdDescription),
              const SizedBox(height: 16),
              CopyableTextRow(text: appUserId),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok)),
          ],
        );
      },
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _packageLabel(AppLocalizations l10n, PurchasePackage package) => switch (package.type) {
    PurchasePackageType.lifetime => l10n.shopPackageLifetime,
    PurchasePackageType.annual => l10n.shopPackageAnnual,
    PurchasePackageType.sixMonth => l10n.shopPackageSixMonth,
    PurchasePackageType.threeMonth => l10n.shopPackageThreeMonth,
    PurchasePackageType.twoMonth => l10n.shopPackageTwoMonth,
    PurchasePackageType.monthly => l10n.shopPackageMonthly,
    PurchasePackageType.weekly => l10n.shopPackageWeekly,
    PurchasePackageType.custom => package.title ?? package.identifier,
    PurchasePackageType.webLink => l10n.shopPackageWebLink,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final service = ref.watch(purchaseServiceProvider);

    if (!service.purchasesSupported) {
      return ShopMessage(icon: Icons.storefront_outlined, text: l10n.proUnavailable);
    }
    final appUserId = widget.data.appUserId;
    final packages = widget.data.packages[widget.purchaseOption] ?? [];
    final ownEntitlement = _ownEntitlement;
    final higherTiers = widget.purchaseOption.includedIn().map((option) => option.entitlement);
    final providedByHigherTier = widget.data.entitlements.any((entitlement) => higherTiers.contains(entitlement.identifier));
    final showShopElements = ownEntitlement == null && !providedByHigherTier;
    final restoreViaDialog = ShopWidget.restoresViaDialog(widget.purchaseOption);
    final showRestore = (service.canRestore || restoreViaDialog) && showShopElements;
    final needsToCopyAppUserId = !service.canRestore && restoreViaDialog && appUserId != null;
    final showDescription = widget.description != null && showShopElements;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDescription) ...[
          Text(widget.description!, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
          const SizedBox(height: 16),
        ],
        if (ownEntitlement != null)
          ShopMessage(
            icon: Icons.favorite,
            text: widget.activeText ?? l10n.shopThankYou,
          )
        else if (providedByHigherTier)
          ShopMessage(icon: Icons.check_circle_outline, text: l10n.shopProvidedByOtherPurchase)
        else ...[
          if (_pendingOption == widget.purchaseOption)
            Card(
              child: ListTile(
                leading: const Icon(Icons.hourglass_top),
                title: Text(l10n.shopPurchasePending),
                trailing: TextButton(onPressed: _isBusy ? null : _resume, child: Text(l10n.shopCheckPurchase)),
              ),
            ),
          if (packages.isEmpty)
            ShopMessage(icon: Icons.storefront_outlined, text: l10n.shopNoPackages)
          else
            for (final package in packages)
              Card(
                child: ListTile(
                  title: Text(_packageLabel(l10n, package)),
                  subtitle: package.type == PurchasePackageType.webLink
                      ? Text(l10n.shopPackageWebLinkDescription)
                      : null,
                  trailing: service.showsPrices && package.price != null
                      ? Text(package.price!, style: Theme.of(context).textTheme.titleMedium)
                      : const Icon(Icons.open_in_new),
                  enabled: !_isBusy,
                  onTap: () => _purchase(package),
                ),
              ),
        ],
        if (showRestore) ...[
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              onPressed: _isBusy ? null : (service.canRestore ? _restore : _restoreViaDialog),
              icon: const Icon(Icons.restore),
              label: Text(l10n.shopRestore),
            ),
          ),
        ],
        if (needsToCopyAppUserId) ...[
          const SizedBox(height: 16),
          Text(l10n.shopPurchaseId, style: Theme.of(context).textTheme.titleSmall),
          CopyableTextRow(text: appUserId),
          Text(
            l10n.shopPurchaseIdDescription,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).hintColor),
          ),
        ],
      ],
    );
  }
}

/// Banner with [icon] and [text] above the content of a shop screen
class ShopNote extends StatelessWidget {
  final IconData icon;
  final String text;

  /// Shows the note in the error colors instead of the tertiary colors
  final bool isError;

  const ShopNote({super.key, required this.icon, required this.text, this.isError = false});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final background = isError ? colorScheme.errorContainer : colorScheme.tertiaryContainer;
    final foreground = isError ? colorScheme.onErrorContainer : colorScheme.onTertiaryContainer;
    return Material(
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(16),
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

/// Centered icon with a text and optional details and action
class ShopMessage extends StatelessWidget {
  final IconData icon;
  final String? text;
  final Widget? action;

  const ShopMessage({super.key, required this.icon, this.text, this.action});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          Icon(icon, size: 48, color: theme.colorScheme.primary),
          if (text != null) Text(text!, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// App user id with a button to copy it
/// [text] in a monospace font with a button that copies it
class CopyableTextRow extends StatelessWidget {
  final String text;

  const CopyableTextRow({super.key, required this.text});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace'))),
        IconButton(
          icon: const Icon(Icons.copy),
          tooltip: l10n.copy,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                ..clearSnackBars()
                ..showSnackBar(SnackBar(content: Text(l10n.copiedToClipboard)));
            }
          },
        ),
      ],
    );
  }
}

/// Asks for the app user id whose purchases should be restored. Returns the trimmed input.
class _RestoreDialog extends StatefulWidget {
  const _RestoreDialog();

  @override
  State<_RestoreDialog> createState() => _RestoreDialogState();
}

class _RestoreDialogState extends State<_RestoreDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.shopRestoreDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.shopRestoreDialogDescription),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(labelText: l10n.shopPurchaseId),
            onSubmitted: (value) => Navigator.pop(context, value.trim()),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: () => Navigator.pop(context, _controller.text.trim()), child: Text(l10n.restore)),
      ],
    );
  }
}
