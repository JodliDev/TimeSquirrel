import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import '../database/database.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum ProState { demo, pro, free }

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final settingsDao = ref.watch(AppDatabase.provider).settingsDao;
  return createPurchaseService(settingsDao);
});

/// The active entitlements of each source, loaded from RevenueCat (see [PurchaseService.loadActiveEntitlements]).
/// Invalidated by the shop whenever it loaded the entitlements.
final activeEntitlementsProvider = FutureProvider<Map<PurchaseSource, List<Entitlement>>>((ref) {
  return ref.watch(purchaseServiceProvider).loadActiveEntitlements();
});

class ProStatusNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final purchaseService = ref.watch(purchaseServiceProvider);
    return await purchaseService.checkProState();
  }
}

final proBoughtStatusProvider = AsyncNotifierProvider<ProStatusNotifier, bool>(ProStatusNotifier.new);

final demoEndDateProvider = Provider<DateTime>((ref) {
  final initialTimestamp = ref.watch(initialTimestampProvider).value;
  return initialTimestamp == null ? clock.now() : DateTime.fromMillisecondsSinceEpoch(initialTimestamp + demoPeriod);
});

final proProvider = StreamProvider<ProState>((ref) async* {
  final bought = ref.watch(proBoughtStatusProvider).value;
  if (bought != null && bought) {
    yield ProState.pro;
    return;
  }
  final endDate = ref.watch(demoEndDateProvider);
  final now = clock.now();
  if (endDate.isBefore(now)) {
    yield ProState.free;
  }
  else {
    yield ProState.demo;
  }
});

final initialTimestampProvider = FutureProvider<int>((ref) async {
  final db = ref.watch(AppDatabase.provider);
  var existsSince = await db.settingsDao.loadEncryptedInt(SettingsKey.existsSince);
  if (existsSince == null) {
    existsSince = await db.hasEntries() ? 0 : clock.now().millisecondsSinceEpoch;
    await db.settingsDao.saveEncryptedInt(SettingsKey.existsSince, existsSince);
  }
  return existsSince;
});