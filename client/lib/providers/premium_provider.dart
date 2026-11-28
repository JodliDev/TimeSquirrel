import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../services/purchase_service.dart';
import 'sync_service_provider.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum PremiumState { demo, premium, free }

class InitialTimestampNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setInitialTimestamp(int status) {
    state = status;
  }
}

final purchaseBackendProvider = Provider<PurchaseBackend>((ref) {
  return createPurchaseBackend(ref.watch(AppDatabase.provider).settingsDao);
});

/// The RevenueCat app user ids of this device and of the sync account
final purchaseUserIdsProvider = FutureProvider<PurchaseUserIds>((ref) async {
  final db = ref.watch(AppDatabase.provider);
  final syncId = await ref.watch(syncStateProvider.selectAsync(syncAppUserId));
  return (device: await loadOrCreateDeviceAppUserId(db.settingsDao), sync: syncId);
});

/// Which Pro subscriptions are active. Also provides purchasing and restoring, which update the status.
class ProStatusNotifier extends AsyncNotifier<ProStatus> {
  PurchaseBackend get _backend => ref.read(purchaseBackendProvider);

  @override
  Future<ProStatus> build() async {
    final backend = ref.watch(purchaseBackendProvider);
    await backend.setUserIds(await ref.watch(purchaseUserIdsProvider.future));
    return backend.loadStatus();
  }

  Future<void> refresh() async {
    await future;
    state = AsyncData(await _backend.loadStatus());
  }

  /// See [PurchaseBackend.purchase]. Returns false if the purchase is finished outside of the app.
  Future<bool> purchase(PurchaseScope scope, PurchasePackage package) async {
    await future;
    final status = await _backend.purchase(scope, package);
    if (status != null) state = AsyncData(status);
    return status != null;
  }

  Future<ProStatus> restore(PurchaseScope scope) async {
    await future;
    final status = await _backend.restore(scope);
    state = AsyncData(status);
    return status;
  }

  /// Replaces the device app user id with [appUserId] (of a previous installation) if it has an active purchase of
  /// this platform. Returns false and keeps the current id otherwise.
  Future<bool> restoreWithAppUserId(String appUserId) async {
    await future;
    if (!await _backend.isDeviceActive(appUserId)) return false;
    final settings = ref.read(AppDatabase.provider).settingsDao;
    await saveDeviceAppUserId(settings, appUserId);
    // The user already knows this id
    await settings.saveBool(SettingsKey.purchaseDeviceUserIdConfirmed, true);
    final ids = await ref.read(purchaseUserIdsProvider.future);
    await _backend.setUserIds((device: appUserId, sync: ids.sync));
    state = AsyncData(await _backend.loadStatus());
    // Last, since this rebuilds this notifier (with the same result)
    ref.invalidate(purchaseUserIdsProvider);
    return true;
  }
}

final proStatusProvider = AsyncNotifierProvider<ProStatusNotifier, ProStatus>(ProStatusNotifier.new);

/// The device app user id if the user still has to save it: The purchase of this platform is active, but can only be
/// restored with this id and the user did not confirm to have saved it yet
final deviceAppUserIdToSaveProvider = FutureProvider<String?>((ref) async {
  final backend = ref.watch(purchaseBackendProvider);
  final status = await ref.watch(proStatusProvider.future);
  if (!backend.showsAppUserId || !status.device) return null;
  final appUserId = backend.appUserId(PurchaseScope.device);
  if (appUserId == null) return null;
  final settings = ref.watch(AppDatabase.provider).settingsDao;
  return await settings.loadBool(SettingsKey.purchaseDeviceUserIdConfirmed) == true ? null : appUserId;
});

final initialTimestampProvider = NotifierProvider<InitialTimestampNotifier, int>(InitialTimestampNotifier.new);
final demoEndDateProvider = Provider<DateTime>((ref) {
  final initialTimestamp = ref.watch(initialTimestampProvider);
  return DateTime.fromMillisecondsSinceEpoch(initialTimestamp + demoPeriod);
});
final premiumProvider = StreamProvider<PremiumState>((ref) async* {
  final status = ref.watch(proStatusProvider).value;
  if (status != null && (status.device || status.sync)) {
    yield PremiumState.premium;
    return;
  }
  final endDate = ref.watch(demoEndDateProvider);
  final now = DateTime.now();
  if (endDate.isBefore(now)) {
    yield PremiumState.free;
  }
  else {
    yield PremiumState.demo;
  }
});

final loadInitialTimestampOnStartProvider = FutureProvider<void>((ref) async {
  final db = ref.watch(AppDatabase.provider);
  var existsSince = await db.settingsDao.loadSignedInt(SettingsKey.existsSince);
  if (existsSince == null) {
    existsSince = await db.hasEntries() ? 0 : DateTime.now().millisecondsSinceEpoch;
    await db.settingsDao.saveSignedInt(SettingsKey.existsSince, existsSince);
  }
  ref.read(initialTimestampProvider.notifier).setInitialTimestamp(existsSince);
});
