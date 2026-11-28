import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/premium_provider.dart';
import '../providers/sync_service_provider.dart';
import '../services/purchase_service.dart';
import '../widgets/purchase_widgets.dart';

/// Lets the user buy lifetime Pro for this platform or for all synced devices, or restore previous purchases
class BuyProScreen extends ConsumerStatefulWidget {
  const BuyProScreen({super.key});

  @override
  ConsumerState<BuyProScreen> createState() => _BuyProScreenState();
}

class _BuyProScreenState extends ConsumerState<BuyProScreen> {
  late final AppLifecycleListener _lifecycleListener;
  bool _isSaveDialogOpen = false;

  @override
  void initState() {
    super.initState();
    // Purchases via web purchase links are finished outside of the app
    _lifecycleListener = AppLifecycleListener(onResume: () => ref.read(proStatusProvider.notifier).refresh());
    // Also covers purchases that were finished while the screen was closed
    ref.listenManual(deviceAppUserIdToSaveProvider, (_, next) {
      // While reloading, the previous value is still available
      if (next case AsyncData(:final value?) when !next.isLoading) _showSaveDialog(value);
    }, fireImmediately: true);
  }

  Future<void> _showSaveDialog(String appUserId) async {
    if (_isSaveDialogOpen || !mounted) return;
    _isSaveDialogOpen = true;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => SaveAppUserIdDialog(appUserId: appUserId),
    );
    if (mounted) {
      await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.purchaseDeviceUserIdConfirmed, true);
      ref.invalidate(deviceAppUserIdToSaveProvider);
    }
    _isSaveDialogOpen = false;
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isTrial = ref.watch(premiumProvider).value == PremiumState.demo;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.buyPro),
          bottom: TabBar(
            unselectedLabelColor: Theme.of(context).appBarTheme.foregroundColor?.withValues(alpha: 0.7),
            tabs: [
              Tab(icon: const Icon(Icons.smartphone), text: l10n.proThisPlatform),
              Tab(icon: const Icon(Icons.devices), text: l10n.proAllSyncedDevices),
            ],
          ),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isTrial) const _TrialNote(),
            const Expanded(
              child: TabBarView(
                children: [
                  _ScopeTab(scope: PurchaseScope.device),
                  _ScopeTab(scope: PurchaseScope.sync),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrialNote extends ConsumerWidget {
  const _TrialNote();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return PurchaseNote(icon: Icons.hourglass_top, text: l10n.proTrialNote(formatDate(ref.watch(demoEndDateProvider))));
  }
}

/// Status or purchase options of [scope]
class _ScopeTab extends ConsumerStatefulWidget {
  final PurchaseScope scope;

  const _ScopeTab({required this.scope});

  @override
  ConsumerState<_ScopeTab> createState() => _ScopeTabState();
}

class _ScopeTabState extends ConsumerState<_ScopeTab> with PurchaseActionMixin {
  PurchaseScope get _scope => widget.scope;

  Future<void> _purchase(PurchasePackage package) =>
      runPurchaseAction(() => ref.read(proStatusProvider.notifier).purchase(_scope, package));

  Future<void> _restore() => runPurchaseAction(() async {
        final status = await ref.read(proStatusProvider.notifier).restore(_scope);
        _showRestoreResult(_scope == PurchaseScope.device ? status.device : status.sync);
      });

  /// Restores the purchase of this platform with the app user id of a previous installation
  Future<void> _restoreWithAppUserId() async {
    final appUserId = await showDialog<String>(context: context, builder: (_) => const RestoreAppUserIdDialog());
    if (appUserId == null) return;
    await runPurchaseAction(() async {
      _showRestoreResult(await ref.read(proStatusProvider.notifier).restoreWithAppUserId(appUserId));
    });
  }

  void _showRestoreResult(bool isActive) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(isActive ? l10n.proRestored : l10n.proNothingRestored)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final backend = ref.watch(purchaseBackendProvider);
    final syncState = ref.watch(syncStateProvider);
    final status = ref.watch(proStatusProvider);

    if (!backend.isAvailable) return CenteredMessage(l10n.proUnavailable);
    if (!syncState.hasValue || !status.hasValue && !status.hasError) return const Center(child: CircularProgressIndicator());

    final isSync = _scope == PurchaseScope.sync;
    final state = syncState.value;
    if (isSync && syncAppUserId(state) == null) {
      return CenteredMessage(
        l10n.proSyncNotSetUp,
        action: FilledButton.icon(
          icon: const Icon(Icons.sync),
          label: Text(l10n.setUpSync),
          onPressed: () => context.push('/serverSync'),
        ),
      );
    }

    final isActive = switch (status.value) {
      null => false,
      final value => isSync ? value.sync : value.device,
    };
    final description = isSync
        ? l10n.proSyncDescription
        : backend.canRestore
            ? l10n.proDeviceStoreDescription
            : l10n.proDeviceDescription;
    // Without store, only the purchase of this platform can be restored (with its app user id).
    // Purchases of the sync account are restored by connecting to it again.
    final onRestore = backend.canRestore
        ? _restore
        : !isSync && backend.showsAppUserId && !isActive
            ? _restoreWithAppUserId
            : null;

    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        Text(description, style: theme.textTheme.bodyLarge),
        if (isSync && !state!.cloudSync) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.dns_outlined, size: 18, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.proSyncDomain(syncDomain(state)), style: theme.textTheme.bodyMedium)),
            ],
          ),
        ],
        const SizedBox(height: 16),
        if (status.hasError) Text(errorMessage(status.error!), style: TextStyle(color: theme.colorScheme.error)),
        if (isActive)
          ActivePurchaseCard(
            scope: _scope,
            icon: Icons.workspace_premium,
            text: isSync ? l10n.proActiveSync : l10n.proActiveDevice,
          )
        else
          PurchasePackageList(scope: _scope, onPurchase: isBusy ? null : _purchase),
        if (onRestore != null) ...[
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: isBusy ? null : onRestore,
              child: Text(l10n.proRestore),
            ),
          ),
        ],
      ],
    );
  }
}
