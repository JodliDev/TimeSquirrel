import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android/android_floating_notification.dart';

/// Shows the floating notification on platforms where it is not part of the widget tree
/// (on desktop platforms it is a window, see `desktop/desktop_windows.dart`). Called by the root widget.
void watchFloatingNotification(WidgetRef ref) {
  if (usesAndroidFloatingNotification) {
    ref.watch(androidFloatingNotificationProvider);
  }
}

/// Asks for the permissions the floating notification needs on the current platform (if it needs any)
Future<void> requestFloatingNotificationPermission() async {
  if (usesAndroidFloatingNotification) {
    await requestAndroidNotificationPermission();
  }
}
