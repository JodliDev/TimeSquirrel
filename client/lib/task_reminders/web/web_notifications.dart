// The browser's Notification API, which only exists on web (see web_notifications_web.dart)
export 'web_notifications_stub.dart' if (dart.library.js_interop) 'web_notifications_web.dart';
