import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/pro_provider.dart';
import '../providers/sync_service_provider.dart';
import '../purchases/purchase_values.dart';
import '../widgets/shop_widget.dart';

/// The tabs of [ShopScreen]. The name is used in the `tab` query parameter of the `/buyPro` route.
enum ShopTab { platform, sync, cloud }

/// Shop for Pro on this platform or on all synced devices, and for the cloud sync subscription
class ShopScreen extends ConsumerWidget {
  static const path = '/buyPro';

  final ShopTab initialTab;

  const ShopScreen({super.key, this.initialTab = ShopTab.platform});

  /// Route location that opens [tab]
  static String location(ShopTab tab) => Uri(path: path, queryParameters: {'tab': tab.name}).toString();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isTrial = ref.watch(proProvider).value == ProState.demo;

    return DefaultTabController(
      length: ShopTab.values.length,
      initialIndex: initialTab.index,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.shop),
          bottom: TabBar(
            tabs: [
              Tab(icon: const Icon(Icons.smartphone), text: l10n.shopTabPlatform),
              Tab(icon: const Icon(Icons.devices), text: l10n.shopTabSync),
              Tab(icon: const Icon(Icons.cloud_outlined), text: l10n.cloudSync),
            ],
          ),
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isTrial)
              ShopNote(
                icon: Icons.hourglass_top,
                text: l10n.proTrialNote,
              ),
            const Expanded(
              child: TabBarView(
                children: [
                  _PlatformTab(),
                  _SyncTab(),
                  _CloudTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlatformTab extends StatelessWidget {
  const _PlatformTab();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ShopWidget(
      purchaseOption: PurchaseOption.device,
      restoreViaDialog: true,
      higherEntitlementTiers: [PurchaseOption.sync.entitlement, PurchaseOption.cloud.entitlement],
      description: l10n.proDeviceDescription(platformName),
      activeText: l10n.proActiveDevice,
    );
  }
}

class _SyncTab extends ConsumerWidget {
  const _SyncTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final syncAppUserId = ref.watch(syncAppUserIdProvider);
    final syncState = ref.watch(syncStateProvider).value;

    return ShopWidget(
      // Reloads when sync is set up or changed
      key: ValueKey(syncAppUserId),
      purchaseOption: PurchaseOption.sync,
      needsSync: syncAppUserId == null,
      needsSyncText: l10n.proSyncNotSetUp,
      higherEntitlementTiers: [PurchaseOption.cloud.entitlement],
      description: l10n.proSyncDescription,
      // Purchases are bound to the domain of self hosted servers (see SyncState.generateSyncAppUserId)
      notice: syncState == null || syncState.cloudSync
          ? null
          : Row(
              children: [
                Icon(Icons.dns_outlined, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.proSyncDomain(syncState.generateSyncDomainString()),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
      activeText: l10n.proActiveSync,
    );
  }
}

/// Subscription of the cloud sync, only available while the cloud server is used. Once the subscription is active,
/// the cloud server is asked to check it (see `SyncService.confirmCloudPayment`).
class _CloudTab extends ConsumerWidget {
  const _CloudTab();

  /// Lets the server check the subscription unless it already knows that the cloud sync is unlocked
  Future<void> _confirm(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    void showMessage(String text) => messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));

    try {
      final syncService = ref.read(syncServiceProvider);
      final state = await syncService.getSyncState();
      if (state == null || !state.hasCredentials || (state.payment?.isUnlocked() ?? false)) return;
      final payment = await syncService.confirmCloudPayment(state, ref.read(purchaseServiceProvider).shop);
      if (!payment.isUnlocked()) showMessage(l10n.cloudPaymentNotConfirmed);
    } catch (e) {
      showMessage(errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final syncState = ref.watch(syncStateProvider);
    final syncAppUserId = ref.watch(syncAppUserIdProvider);
    if (!syncState.hasValue) return const Center(child: CircularProgressIndicator());

    final state = syncState.value;
    final usesCloud = state != null && state.cloudSync && state.hasCredentials;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ShopWidget(
            // Reloads when sync is set up or changed
            key: ValueKey(syncAppUserId),
            purchaseOption: PurchaseOption.cloud,
            // Shows a notice to set up cloud sync instead of the shop
            needsSync: !usesCloud || syncAppUserId == null,
            needsSyncText: l10n.cloudNotUsed,
            description: l10n.cloudDescription,
            activeText: l10n.cloudActive,
            onActive: () => _confirm(context, ref),
          ),
        ),
      ],
    );
  }
}
