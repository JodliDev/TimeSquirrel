import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../purchases/purchase_info.dart';
import '../purchases/purchase_values.dart';
import 'pro_provider.dart';

/// Whether the floating window (desktop) or floating notification (mobile) is hidden. Otherwise it is shown while a
/// timeblock is active or a recording is running.
/// This is a pro feature, so it is always hidden while pro features are locked (the saved setting is kept).
final hideFloatingNotificationProvider =
    AsyncNotifierProvider<HideFloatingNotificationNotifier, bool>(HideFloatingNotificationNotifier.new);

class HideFloatingNotificationNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final unlocked = ref.watch(proProvider.select((pro) => pro.value != null && pro.value != ProState.free));
    if (!unlocked) {
      return true;
    }
    return await ref.watch(AppDatabase.provider).settingsDao.loadBool(SettingsKey.hideFloatingNotification) ?? false;
  }

  Future<void> set(bool value) async {
    // Saved first, since the notifications on mobile platforms read the setting from the database when the state changes
    await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.hideFloatingNotification, value);
    state = AsyncData(value);
  }
}

/// [hideFloatingNotificationProvider] without Riverpod (e.g. in a background isolate of a notification).
/// Pro features are only checked with the saved data, as RevenueCat might not be available there.
Future<bool> loadHideFloatingNotification(AppDatabase db) async {
  final settingsDao = db.settingsDao;
  if (await settingsDao.loadBool(SettingsKey.hideFloatingNotification) ?? false) {
    return true;
  }
  final existsSince = await settingsDao.loadEncryptedInt(SettingsKey.existsSince);
  if (existsSince != null && existsSince + demoPeriod > clock.now().millisecondsSinceEpoch) {
    return false;
  }
  final purchaseInfo = PurchaseInfo.fromJson(await settingsDao.loadEncryptedString(SettingsKey.purchaseInfo) ?? '{}');
  return !PurchaseSource.values.any((source) => purchaseInfo.slot(source).isActive);
}
