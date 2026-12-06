import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import 'pro_provider.dart';

/// Whether closing the main window keeps the app running in the tray (desktop platforms only).
/// Otherwise, closing the main window closes the app.
/// This is a pro feature, so it is always false while pro features are locked (the saved setting is kept).
final closeToTrayProvider = AsyncNotifierProvider<CloseToTrayNotifier, bool>(CloseToTrayNotifier.new);

class CloseToTrayNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final unlocked = ref.watch(proProvider.select((pro) => pro.value != null && pro.value != ProState.free));
    if (!unlocked) {
      return false;
    }
    return await ref.watch(AppDatabase.provider).settingsDao.loadBool(SettingsKey.closeToTray) ?? false;
  }

  Future<void> set(bool value) async {
    state = AsyncData(value);
    await ref.read(AppDatabase.provider).settingsDao.saveBool(SettingsKey.closeToTray, value);
  }
}
