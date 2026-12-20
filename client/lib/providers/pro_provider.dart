import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import '../database/database.dart';
import 'team_info_provider.dart';

const demoPeriod = 1000 * 60 * 60 * 24 * 60;

enum ProState { demo, pro, free }

final purchaseServiceProvider = Provider<PurchaseService>((ref) {
  final settingsDao = ref.watch(AppDatabase.provider).settingsDao;
  return createPurchaseService(settingsDao);
});

/// Number of members of the team, null if the user is not part of a team or the members are not known yet.
/// Team subscriptions like pro_team_5 only unlock Pro for teams that are small enough (see [memberLimitOf]).
final teamMemberCountProvider = Provider<int?>((ref) {
  return ref.watch(teamInfoProvider.select((info) => info.value?.members.length));
});

/// The active entitlements of each source, loaded from RevenueCat (see [PurchaseService.loadActiveEntitlements]).
/// Invalidated by the shop whenever it loaded the entitlements.
final activeEntitlementsProvider = FutureProvider<Map<PurchaseSource, List<Entitlement>>>((ref) {
  final teamMemberCount = ref.watch(teamMemberCountProvider);
  return ref.watch(purchaseServiceProvider).loadActiveEntitlements(teamMemberCount: teamMemberCount);
});

class ProStatusNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final purchaseService = ref.watch(purchaseServiceProvider);
    final teamMemberCount = ref.watch(teamMemberCountProvider);
    return await purchaseService.checkProState(teamMemberCount: teamMemberCount);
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
/// Whether the dialog that the trial of Pro ended should be shown (see TrialEndedDialog).
/// True once after the trial ended without Pro being bought. Unlike [proProvider], which is [ProState.free] while
/// the purchases are still loading, this waits for them.
final trialEndedDialogProvider = FutureProvider<bool>((ref) async {
  final settingsDao = ref.watch(AppDatabase.provider).settingsDao;
  if (await settingsDao.loadBool(SettingsKey.trialEndedDialogShown) ?? false) {
    return false;
  }
  // Not demoEndDateProvider: while the start of the trial is loading, it treats the trial as ended
  final initialTimestamp = await ref.watch(initialTimestampProvider.future);
  final endDate = DateTime.fromMillisecondsSinceEpoch(initialTimestamp + demoPeriod);
  if (endDate.isAfter(clock.now())) {
    return false;
  }
  return !await ref.watch(proBoughtStatusProvider.future);
});
