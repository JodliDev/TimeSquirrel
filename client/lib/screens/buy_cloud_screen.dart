import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../database/sync_state/sync_states.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/premium_provider.dart';
import '../providers/sync_service_provider.dart';
import '../services/purchase_service.dart';
import '../widgets/cloud_payment_status.dart';
import '../widgets/purchase_widgets.dart';

/// Lets the user buy a subscription of the cloud sync or restore previous purchases.
/// After each purchase, the cloud server is asked to check the subscription (see `SyncService.confirmCloudPayment`).
class BuyCloudScreen extends ConsumerStatefulWidget {
  const BuyCloudScreen({super.key});

  @override
  ConsumerState<BuyCloudScreen> createState() => _BuyCloudScreenState();
}

class _BuyCloudScreenState extends ConsumerState<BuyCloudScreen> with PurchaseActionMixin {
  late final AppLifecycleListener _lifecycleListener;

  /// Whether a purchase is finished outside of the app (via a web purchase link)
  bool _awaitingExternalPurchase = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(onResume: () {
      if (_awaitingExternalPurchase && !isBusy) runPurchaseAction(_confirmPurchase);
    });
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  /// Lets the server check the subscription. Returns whether the cloud sync is unlocked now.
  Future<bool> _confirm() async {
    final syncService = ref.read(syncServiceProvider);
    final state = await syncService.getSyncState();
    if (state == null || !state.hasCredentials) return false;
    final payment = await syncService.confirmCloudPayment(state, ref.read(purchaseBackendProvider).shop);
    return payment.isUnlocked();
  }

  Future<void> _confirmPurchase() async {
    final unlocked = await _confirm();
    if (unlocked) {
      _awaitingExternalPurchase = false;
    } else if (mounted) {
      _showSnackBar(AppLocalizations.of(context)!.cloudPaymentNotConfirmed);
    }
  }

  void _showSnackBar(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _purchase(PurchasePackage package) => runPurchaseAction(() async {
        final finished = await ref.read(proStatusProvider.notifier).purchase(PurchaseScope.cloud, package);
        if (finished) {
          await _confirmPurchase();
        } else {
          _awaitingExternalPurchase = true;
        }
      });

  Future<void> _restore() => runPurchaseAction(() async {
        await ref.read(proStatusProvider.notifier).restore(PurchaseScope.cloud);
        final unlocked = await _confirm();
        if (!mounted) return;
        final l10n = AppLocalizations.of(context)!;
        _showSnackBar(unlocked ? l10n.proRestored : l10n.proNothingRestored);
      });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.buyCloud)),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final backend = ref.watch(purchaseBackendProvider);
    final syncState = ref.watch(syncStateProvider);

    if (!backend.isAvailable) return CenteredMessage(l10n.proUnavailable);
    if (!syncState.hasValue) return const Center(child: CircularProgressIndicator());

    final state = syncState.value;
    if (state == null || !state.cloudSync || !state.hasCredentials) {
      return CenteredMessage(
        l10n.cloudNotUsed,
        action: FilledButton.icon(
          icon: const Icon(Icons.sync),
          label: Text(l10n.setUpSync),
          onPressed: () => context.push('/serverSync'),
        ),
      );
    }

    final payment = state.payment ?? const CloudPaymentState();
    final statusText = cloudPaymentStatusText(l10n, payment);
    final isExpired = payment.isExpired();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (statusText != null)
          PurchaseNote(
            icon: isExpired ? Icons.cloud_off : Icons.hourglass_top,
            text: statusText,
            isError: isExpired,
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              Text(l10n.cloudDescription, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
              if (payment.isUnlocked())
                ActivePurchaseCard(scope: PurchaseScope.cloud, icon: Icons.cloud_done, text: l10n.cloudActive)
              else
                PurchasePackageList(scope: PurchaseScope.cloud, onPurchase: isBusy ? null : _purchase),
              if (backend.canRestore) ...[
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: isBusy ? null : _restore,
                    child: Text(l10n.proRestore),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
