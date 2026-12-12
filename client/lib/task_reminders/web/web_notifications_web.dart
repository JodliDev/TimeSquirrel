import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Notifications of the browser, used instead of flutter_local_notifications on web: its web implementation
/// registers its own service worker, which would replace `sw.js` (see `workbox/generate-sw.cjs`) and break offline use.
/// Clicks on the notifications are handled by `web/notification_click.js`, which `sw.js` imports.

/// The browser supports notifications (only in secure contexts, i.e. https or localhost)
bool get _isSupported => globalContext.has('Notification');

/// Asks for the permission to show notifications, if the user was not asked yet.
/// Browsers only show the request in response to a user interaction (e.g. a button press).
Future<void> requestWebNotificationPermission() async {
  try {
    if (_isSupported && web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (error) {
    debugPrint('Could not request the notification permission: $error');
  }
}

/// Shows a notification (replacing the one with the same [tag]), if the permission was granted.
/// Uses the service worker if there is one, which is the only way on Android.
Future<void> showWebNotification({required String title, String? body, required String tag}) async {
  if (!_isSupported || web.Notification.permission != 'granted') return;
  final options = web.NotificationOptions(body: body ?? '', tag: tag, icon: '/icons/Icon-192.png');
  try {
    final navigator = web.window.navigator as JSObject;
    final registration = navigator.has('serviceWorker')
        ? await web.window.navigator.serviceWorker.getRegistration().toDart
        : null;
    if (registration != null) {
      await registration.showNotification(title, options).toDart;
    } else {
      // Without service worker (e.g. during development, where sw.js does not exist)
      web.Notification(title, options);
    }
  } catch (error) {
    debugPrint('Could not show a notification: $error');
  }
}
