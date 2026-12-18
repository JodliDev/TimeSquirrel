import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../purchases/purchase_info.dart';
import '../purchases/purchase_values.dart';
import 'pro_provider.dart';

/// Whether the floating window (desktop) or floating notification (mobile) is shown while a recording is running.
/// Timeblocks show theirs regardless (if they have one).
/// This is a pro feature, so it is always false while pro features are locked (the saved setting is kept).
final showRecordingFloatingNotificationProvider =
    AsyncNotifierProvider<ShowRecordingFloatingNotificationNotifier, bool>(ShowRecordingFloatingNotificationNotifier.new);

class ShowRecordingFloatingNotificationNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final unlocked = ref.watch(proProvider.select((pro) => pro.value != null && pro.value != ProState.free));
    if (!unlocked) {
      return false;
    }
    return await ref.watch(AppDatabase.provider).settingsDao.loadBool(SettingsKey.showRecordingFloatingNotification) ??
        false;
  }

  Future<void> set(bool value) async {
    state = AsyncData(value);
    await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.showRecordingFloatingNotification, value);
  }
}

/// [showRecordingFloatingNotificationProvider] without Riverpod (e.g. in a background isolate of a notification).
/// Pro features are only checked with the saved data, as RevenueCat might not be available there.
Future<bool> loadShowRecordingFloatingNotification(AppDatabase db) async {
  final settingsDao = db.settingsDao;
  if (!(await settingsDao.loadBool(SettingsKey.showRecordingFloatingNotification) ?? false)) {
    return false;
  }
  final existsSince = await settingsDao.loadEncryptedInt(SettingsKey.existsSince);
  if (existsSince != null && existsSince + demoPeriod > clock.now().millisecondsSinceEpoch) {
    return true;
  }
  final purchaseInfo = PurchaseInfo.fromJson(await settingsDao.loadEncryptedString(SettingsKey.purchaseInfo) ?? '{}');
  return PurchaseSource.values.any((source) => purchaseInfo.slot(source).isActive);
}
