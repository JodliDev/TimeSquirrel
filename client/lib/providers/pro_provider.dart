import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import '../database/database.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum ProState { demo, pro, free }

/// The app user id of the current sync account. Null if sync is not set up.
/// Only notifies listeners if the id changes, not on every change of the [SyncState].
final syncAppUserIdProvider = Provider<String?>((ref) {
  return ref.watch(syncStateProvider.select((state) => state.value?.generateSyncAppUserId()));
});

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final settingsDao = ref.watch(AppDatabase.provider).settingsDao;
  final syncAppUserId = ref.watch(syncAppUserIdProvider);
  return createPurchaseService(settingsDao, syncAppUserId);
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
  return initialTimestamp == null ? DateTime.now() : DateTime.fromMillisecondsSinceEpoch(initialTimestamp + demoPeriod);
});

final proProvider = StreamProvider<ProState>((ref) async* {
  final bought = ref.watch(proBoughtStatusProvider).value;
  if (bought != null && bought) {
    yield ProState.pro;
    return;
  }
  final endDate = ref.watch(demoEndDateProvider);
  final now = DateTime.now();
  if (endDate.isBefore(now)) {
    yield ProState.free;
  }
  else {
    yield ProState.demo;
  }
});

final initialTimestampProvider = FutureProvider<int>((ref) async {
  final db = ref.watch(AppDatabase.provider);
  var existsSince = await db.settingsDao.loadSignedInt(SettingsKey.existsSince);
  if (existsSince == null) {
    existsSince = await db.hasEntries() ? 0 : DateTime.now().millisecondsSinceEpoch;
    await db.settingsDao.saveSignedInt(SettingsKey.existsSince, existsSince);
  }
  return existsSince;
});