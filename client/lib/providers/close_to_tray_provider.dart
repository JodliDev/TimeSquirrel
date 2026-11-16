import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether closing the main window keeps the app running in the tray (desktop platforms only).
/// Otherwise, closing the main window closes the app.
final closeToTrayProvider = AsyncNotifierProvider<CloseToTrayNotifier, bool>(CloseToTrayNotifier.new);

class CloseToTrayNotifier extends AsyncNotifier<bool> {
  static const _key = 'closeToTray';

  @override
  Future<bool> build() async => await SharedPreferencesAsync().getBool(_key) ?? false;

  Future<void> set(bool value) async {
    state = AsyncData(value);
    await SharedPreferencesAsync().setBool(_key, value);
  }
}
