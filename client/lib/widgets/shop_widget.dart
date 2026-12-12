import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/pro_provider.dart';
import '../purchases/purchase_values.dart';
import '../services/purchase_service.dart';

/// Something that has to be set up before a [PurchaseOption] can be purchased (e.g. sync or a team)
class ShopRequirement {
  final String text;

  /// Label of the button that opens [location]
  final String actionLabel;

  /// Route location where the requirement can be set up
  final String location;

  const ShopRequirement({required this.text, required this.actionLabel, required this.location});
}

/// Lists the packages of [purchaseOption] that can be purchased, or a message if they are not needed.
/// Does not scroll by itself, so it has to be placed in a scrollable.
class ShopWidget extends ConsumerStatefulWidget {
  final PurchaseOption purchaseOption;

  /// Purchases can be restored by entering an app user id (only for [PurchaseOption.device])
  final bool restoreViaDialog;

  /// Has to be set up before [purchaseOption] can be purchased. Shown instead of the packages.
  final ShopRequirement? requirement;

  /// Explains what [purchaseOption] unlocks. Shown above the packages.
  final String? description;

  /// Shown below [description], e.g. for restrictions of the purchase
  final Widget? notice;

  /// Shown instead of the default thank you message while [purchaseOption] is active
  final String? activeText;

  /// Called whenever [purchaseOption] was found to be active after loading (e.g. after a purchase or restore),
  /// so that the purchase can be confirmed elsewhere (e.g. by a server)
  final Future<void> Function()? onActive;

  /// Moves the purchases to another domain (only for self hosted servers, see `SyncService.transferDomain`).
  /// Shown as a button below the restore button. Returns whether purchases were moved, in which case they are loaded again.
  final Future<bool> Function()? onTransferDomain;

  const ShopWidget({
    super.key,
    required this.purchaseOption,
    this.restoreViaDialog = false,
    this.requirement,
    this.description,
    this.notice,
    this.activeText,
    this.onActive,
    this.onTransferDomain,
  });

  @override
  ConsumerState<ShopWidget> createState() => _ShopWidgetState();
}

class _ShopWidgetState extends ConsumerState<ShopWidget> {
  late final AppLifecycleListener _lifecycleListener;

  bool _isLoading = true;
  bool _isBusy = false;
  bool _loadingFailed = false;
  bool _isPending = false;
  String? _appUserId;
  /// Active entitlements of all app user ids (see [PurchaseService.loadCachedEntitlements])
  List<Entitlement> _activeEntitlements = [];

  /// Whether [_appUserId] itself has active entitlements
  bool _appUserIdIsActive = false;
  List<PurchasePackage> _packages = [];

  PurchaseService get _service => ref.read(purchaseServiceProvider);

  Entitlement? get _ownEntitlement => _activeEntitlements
      .where((entitlement) => entitlement.identifier == widget.purchaseOption.entitlement)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: _resume);
    _init();
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (widget.requirement != null || !_service.purchasesSupported) {
      setState(() => _isLoading = false);
      return;
    }
    await _resume();
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadingFailed = false;
    });
    try {
      final service = _service;
      final appUserId = await service.getAppUserId(widget.purchaseOption.appUserIdType);
      if (appUserId == null) {
        throw StateError('No app user id for ${widget.purchaseOption.name}');
      }
      // Refreshes the cache for appUserId. Entitlements of the other app user id type are taken from the cache.
      final (ownEntitlements, packages) = await (
        service.loadSubscriptions(appUserId),
        service.loadPackages(widget.purchaseOption, appUserId),
      ).wait;
      final entitlements = await service.loadCachedEntitlements();
      // Updates the status of the other plans as well
      ref.invalidate(cachedEntitlementsProvider);
      if (!mounted) return;
      setState(() {
        _appUserId = appUserId;
        _appUserIdIsActive = ownEntitlements.isNotEmpty;
        _activeEntitlements = entitlements;
        _packages = packages;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingFailed = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
    if (mounted && !_loadingFailed && _ownEntitlement != null) {
      await widget.onActive?.call();
    }
  }

  /// Checks whether a pending purchase (e.g. via a web purchase link) was finished in the meantime
  Future<void> _resume() async {
    if (widget.requirement != null || !_service.purchasesSupported) return;
    final result = await _service.resumePurchase(widget.purchaseOption);
    if (!mounted) return;
    setState(() => _isPending = result.state == ResumeState.pending || result.state == ResumeState.failed);
    switch (result.state) {
      case ResumeState.finished:
        await _onPurchaseFinished(result.purchase!.appUserId);
      case ResumeState.expired:
        _showMessage(AppLocalizations.of(context)!.shopPurchaseExpired);
      case ResumeState.none:
      case ResumeState.pending:
      case ResumeState.failed:
        break;
    }
  }

  Future<void> _onPurchaseFinished(String appUserId) async {
    ref.invalidate(proBoughtStatusProvider);
    await _load();
    if (mounted && !ref.read(purchaseServiceProvider).canRestore && widget.restoreViaDialog) {
      await _showSaveAppUserIdDialog(appUserId);
    }
  }

  Future<void> _purchase(PurchasePackage package) async {
    setState(() => _isBusy = true);
    try {
      final outcome = await _service.purchase(widget.purchaseOption, package);
      if (!mounted) return;
      setState(() => _isPending = outcome == PurchaseOutcome.pending);
      if (outcome == PurchaseOutcome.finished) {
        await _onPurchaseFinished(_appUserId!);
      }
    } catch (e) {
      if (mounted) _showMessage(AppLocalizations.of(context)!.shopPurchaseFailed(e.toString()));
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
      await _load();
      if (!mounted) return;
      final l10n = AppLocalizations.of(context)!;
      _showMessage(restored ? l10n.shopRestored : l10n.shopNothingToRestore);
    } catch (e) {
      if (mounted) _showMessage(AppLocalizations.of(context)!.shopRestoreFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Restores the purchases by replacing the app user id with one entered by the user
  Future<void> _restoreViaDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final appUserId = await showDialog<String>(context: context, builder: (_) => const _RestoreDialog());
    if (appUserId == null || appUserId.isEmpty || !mounted) return;

    if (!_service.isValidAppUserId(widget.purchaseOption.appUserIdType, appUserId)) {
      _showMessage(l10n.shopInvalidPurchaseId);
      return;
    }
    if (appUserId != _appUserId && _appUserIdIsActive && !await _confirmReplaceActive()) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      // Only saves appUserId if it has entitlements
      final entitlements = await _service.loadSubscriptions(appUserId);
      ref.invalidate(proBoughtStatusProvider);
      await _load();
      if (mounted) _showMessage(entitlements.isEmpty ? l10n.shopNothingToRestore : l10n.shopRestored);
    } catch (e) {
      if (mounted) _showMessage(l10n.shopRestoreFailed(e.toString()));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _transferDomain() async {
    setState(() => _isBusy = true);
    try {
      if (await widget.onTransferDomain!()) {
        ref.invalidate(proBoughtStatusProvider);
        await _load();
      }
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
      return _Message(icon: Icons.storefront_outlined, text: l10n.proUnavailable);
    }
    final requirement = widget.requirement;
    if (requirement != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.description != null) ...[
            Text(widget.description!, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
          ],
          _Message(
            icon: Icons.lock_outline,
            text: requirement.text,
            action: ElevatedButton.icon(
              onPressed: () => context.push(requirement.location),
              icon: const Icon(Icons.settings_outlined),
              label: Text(requirement.actionLabel),
            ),
          ),
        ],
      );
    }
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadingFailed) {
      return _Message(
        icon: Icons.cloud_off_outlined,
        text: l10n.shopLoadingFailed,
        action: ElevatedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: Text(l10n.retry)),
      );
    }

    final ownEntitlement = _ownEntitlement;
    final higherTiers = widget.purchaseOption.includedIn().map((option) => option.entitlement);
    final providedByHigherTier = _activeEntitlements.any((entitlement) => higherTiers.contains(entitlement.identifier));
    final showShopElements = ownEntitlement == null && !providedByHigherTier;
    final showRestore = (service.canRestore || widget.restoreViaDialog) && showShopElements;
    final needsToCopyAppUserId = !service.canRestore && widget.restoreViaDialog && _appUserId != null;
    final showDescription = widget.description != null && showShopElements;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showDescription)
          Text(widget.description!, style: Theme.of(context).textTheme.bodyLarge, textAlign: TextAlign.center),
        if (widget.notice != null) ...[
          const SizedBox(height: 8),
          widget.notice!,
        ],
        if (widget.description != null || widget.notice != null) const SizedBox(height: 16),
        if (ownEntitlement != null)
          _Message(
            icon: Icons.favorite,
            text: widget.activeText ?? l10n.shopThankYou,
          )
        else if (providedByHigherTier)
          _Message(icon: Icons.check_circle_outline, text: l10n.shopProvidedByOtherPurchase)
        else ...[
          if (_isPending)
            Card(
              child: ListTile(
                leading: const Icon(Icons.hourglass_top),
                title: Text(l10n.shopPurchasePending),
                trailing: TextButton(onPressed: _isBusy ? null : _resume, child: Text(l10n.shopCheckPurchase)),
              ),
            ),
          if (_packages.isEmpty)
            _Message(icon: Icons.storefront_outlined, text: l10n.shopNoPackages)
          else
            for (final package in _packages)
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
        if (widget.onTransferDomain != null) ...[
          SizedBox(height: showRestore ? 4 : 16),
          Center(
            child: TextButton.icon(
              onPressed: _isBusy ? null : _transferDomain,
              icon: const Icon(Icons.swap_horiz),
              label: Text(l10n.shopTransferDomain),
            ),
          ),
        ],
        if (needsToCopyAppUserId) ...[
          const SizedBox(height: 16),
          Text(l10n.shopPurchaseId, style: Theme.of(context).textTheme.titleSmall),
          CopyableTextRow(text: _appUserId!),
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
class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Message({required this.icon, required this.text, this.action});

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
          Text(text, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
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
