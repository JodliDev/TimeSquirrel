import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../floating_notification/floating_notification_provider.dart';
import 'hide_floating_notification_provider.dart';

/// Whether the main window was closed into the tray (desktop platforms only, see `DesktopWindows`)
final mainWindowInTrayProvider = NotifierProvider<MainWindowInTrayNotifier, bool>(MainWindowInTrayNotifier.new);

class MainWindowInTrayNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// Whether the floating window (desktop platforms) is shown: while a timeblock is active or a recording is running, and
/// always while the main window is in the tray. Never if it is disabled or locked (see [hideFloatingNotificationProvider]).
final showFloatingWindowProvider = Provider<bool>((ref) {
  if (ref.watch(hideFloatingNotificationProvider).value ?? true) return false;
  return ref.watch(mainWindowInTrayProvider) || ref.watch(floatingNotificationStateProvider) != null;
});
