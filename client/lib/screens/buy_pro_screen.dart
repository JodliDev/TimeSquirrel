import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/premium_provider.dart';
import '../providers/sync_service_provider.dart';
import '../services/purchase_service.dart';

/// Subscriptions that can be bought for [ProScope]
final proPackagesProvider = FutureProvider.family<List<ProPackage>, ProScope>((ref, scope) async {
  // The user ids have to be set before
  await ref.watch(proStatusProvider.future);
  return ref.watch(purchaseBackendProvider).loadPackages(scope);
});

/// Lets the user buy Pro for this device or for all synced devices, or restore previous purchases
class BuyProScreen extends ConsumerStatefulWidget {
  const BuyProScreen({super.key});

  @override
  ConsumerState<BuyProScreen> createState() => _BuyProScreenState();
}

class _BuyProScreenState extends ConsumerState<BuyProScreen> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    // Purchases via web purchase links are finished outside of the app
    _lifecycleListener = AppLifecycleListener(onResume: () => ref.read(proStatusProvider.notifier).refresh());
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
      length: ProScope.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.buyPro),
          bottom: TabBar(
            tabs: [
              Tab(icon: const Icon(Icons.smartphone), text: l10n.proThisDevice),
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
                  _ScopeTab(scope: ProScope.device),
                  _ScopeTab(scope: ProScope.sync),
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
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Icon(Icons.hourglass_top, color: colorScheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                l10n.proTrialNote(formatDate(ref.watch(demoEndDateProvider))),
                style: TextStyle(color: colorScheme.onTertiaryContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Status or subscriptions of [scope]
class _ScopeTab extends ConsumerStatefulWidget {
  final ProScope scope;

  const _ScopeTab({required this.scope});

  @override
  ConsumerState<_ScopeTab> createState() => _ScopeTabState();
}

class _ScopeTabState extends ConsumerState<_ScopeTab> {
  bool _isBusy = false;

  ProScope get _scope => widget.scope;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _isBusy = true);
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
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _purchase(ProPackage package) =>
      _run(() => ref.read(proStatusProvider.notifier).purchase(_scope, package));

  Future<void> _restore() => _run(() async {
        final status = await ref.read(proStatusProvider.notifier).restore(_scope);
        if (!mounted) return;
        final l10n = AppLocalizations.of(context)!;
        final isActive = _scope == ProScope.device ? status.device : status.sync;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(isActive ? l10n.proRestored : l10n.proNothingRestored)));
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final backend = ref.watch(purchaseBackendProvider);
    final syncState = ref.watch(syncStateProvider);
    final status = ref.watch(proStatusProvider);

    if (!backend.isAvailable) return _Message(l10n.proUnavailable);
    if (!syncState.hasValue || !status.hasValue && !status.hasError) return const Center(child: CircularProgressIndicator());

    final isSync = _scope == ProScope.sync;
    final state = syncState.value;
    if (isSync && syncAppUserId(state) == null) {
      return _Message(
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
        if (isActive) _buildActive(context, backend) else ..._buildPackages(context, backend),
        if (backend.canRestore) ...[
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: _isBusy ? null : _restore,
              child: Text(l10n.proRestore),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActive(BuildContext context, PurchaseBackend backend) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final appUserId = backend.appUserId(_scope);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.workspace_premium, color: theme.colorScheme.primary, size: 32),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _scope == ProScope.sync ? l10n.proActiveSync : l10n.proActiveDevice,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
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

  List<Widget> _buildPackages(BuildContext context, PurchaseBackend backend) {
    final l10n = AppLocalizations.of(context)!;
    final packages = ref.watch(proPackagesProvider(_scope));
    return switch (packages) {
      AsyncValue(hasValue: false, isLoading: true) => [const Center(child: CircularProgressIndicator())],
      AsyncValue(:final error?) => [Text(errorMessage(error), style: TextStyle(color: Theme.of(context).colorScheme.error))],
      AsyncValue(:final value) when value == null || value.isEmpty => [Text(l10n.proNoPackages)],
      AsyncValue(value: final value!) => [
          for (final package in value)
            _PackageTile(
              package: package,
              saving: savingPercent(package, value.where((p) => p.period == ProPeriod.monthly).firstOrNull),
              onTap: _isBusy ? null : () => _purchase(package),
            ),
          if (!backend.showsPrices) ...[
            const SizedBox(height: 8),
            Text(l10n.proBuyInBrowser, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
    };
  }
}

class _PackageTile extends StatelessWidget {
  final ProPackage package;
  final int? saving;
  final VoidCallback? onTap;

  const _PackageTile({required this.package, required this.saving, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final title = switch (package.period) {
      ProPeriod.yearly => l10n.proYearly,
      ProPeriod.sixMonths => l10n.proSixMonths,
      ProPeriod.monthly => l10n.proMonthly,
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

/// Centered [text] with an optional [action] below
class _Message extends StatelessWidget {
  final String text;
  final Widget? action;

  const _Message(this.text, {this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
