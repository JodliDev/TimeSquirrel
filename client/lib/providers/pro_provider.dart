import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import '../database/database.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum ProState { demo, pro, free }

/// The app user id of the current sync account. Null if sync is not set up.
/// Only notifies listeners if the id changes, not on every change of the [SyncState].
final syncAppUserIdProvider = Provider<String?>((ref) {
  return ref.watch(syncStateProvider.select((state) => state.value?.generateSyncAppUserId()));
});

/// The app user id of the team of the current sync account. Null if sync is not set up or the account is not part of
/// a team. Only notifies listeners if the id changes.
final teamAppUserIdProvider = Provider<String?>((ref) {
  final domain = ref.watch(syncStateProvider.select((state) {
    final syncState = state.value;
    return syncState?.generateSyncAppUserId() == null ? null : syncState!.generateSyncDomainString();
  }));
  if (domain == null) {
    return null;
  }
  return ref.watch(teamStateProvider.select((state) => state.value?.generateTeamAppUserId(domain)));
});

final accountAppUserIdsProvider = Provider<AccountAppUserIds>((ref) {
  return (sync: ref.watch(syncAppUserIdProvider), team: ref.watch(teamAppUserIdProvider));
});

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final settingsDao = ref.watch(AppDatabase.provider).settingsDao;
  return createPurchaseService(settingsDao, ref.watch(accountAppUserIdsProvider));
});

/// The active entitlements of all app user ids as they were cached by the last check (see
/// [PurchaseService.loadCachedEntitlements]). Invalidated by the shop whenever it loaded the entitlements.
final cachedEntitlementsProvider = FutureProvider<List<Entitlement>>((ref) {
  return ref.watch(purchaseServiceProvider).loadCachedEntitlements();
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
  var existsSince = await db.settingsDao.loadSignedInt(SettingsKey.existsSince);
  if (existsSince == null) {
    existsSince = await db.hasEntries() ? 0 : clock.now().millisecondsSinceEpoch;
    await db.settingsDao.saveSignedInt(SettingsKey.existsSince, existsSince);
  }
  return existsSince;
});