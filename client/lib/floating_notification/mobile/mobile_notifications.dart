import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/timeblocks_provider.dart';
import '../floating_notification_provider.dart';

/// Code shared by the floating notification on mobile platforms (Android and iOS),
/// where it is a system notification that also has to be updated while the app is not running.

final notificationsPlugin = FlutterLocalNotificationsPlugin();

bool _isInitialized = false;

/// Initializes [notificationsPlugin] once per isolate (also in background isolates).
/// [onBackgroundResponse] handles the buttons of the notification, it is called in a background isolate.
Future<void> initializeNotifications(
  InitializationSettings settings,
  DidReceiveBackgroundNotificationResponseCallback onBackgroundResponse,
) async {
  if (_isInitialized) {
    return;
  }
  await notificationsPlugin.initialize(settings: settings, onDidReceiveBackgroundNotificationResponse: onBackgroundResponse);
  _isInitialized = true;
}

/// Keeps the floating notification of a mobile platform in sync while the app is running:
/// [refresh] is called whenever [floatingNotificationStateProvider] or the timeblocks change.
/// [requestPermission] is called the first time the floating notification should be shown.
Provider<void> createFloatingNotificationSyncProvider({
  required Future<void> Function(AppDatabase db) refresh,
  required Future<void> Function() requestPermission,
}) {
  var requestedPermission = false;
  return Provider<void>((ref) {
    final db = ref.watch(AppDatabase.provider);
    ref.listen(floatingNotificationStateProvider, (_, state) {
      // A recording also shows the notification, so the permission is not only requested in the timeblock dialog.
      // iOS discards notifications that are scheduled before the permission was granted.
      if (state != null && !requestedPermission) {
        requestedPermission = true;
        requestPermission().then((_) => refresh(db));
      } else {
        refresh(db);
      }
    }, fireImmediately: true);
    // Upcoming changes depend on all timeblocks (not only on the current state)
    ref.listen(allTimeblocksProvider, (_, __) => refresh(db));
  });
}

Future<void> _pendingTask = Future.value();

/// Runs [task] after all previously started tasks have finished (so an older state never replaces a newer one).
/// Errors are logged, as the notification is not essential for the app.
Future<void> runSerialized(String description, Future<void> Function() task) {
  return _pendingTask = _pendingTask.then((_) async {
    try {
      await task();
    } catch (error, stackTrace) {
      debugPrint('Could not $description: $error\n$stackTrace');
    }
  });
}

/// Identifies what a notification shows on the day of [time],
/// e.g. to detect whether a dismissed notification would show something else.
String floatingNotificationKey(FloatingNotificationState state, DateTime time) {
  final day = '${time.year}-${time.month}-${time.day}';
  return [day, state.project.id, state.recording?.id ?? '', state.description ?? ''].join('|');
}

/// The localizations of the platform locale (there is no BuildContext in background isolates)
AppLocalizations lookupPlatformLocalizations() {
  final locale = PlatformDispatcher.instance.locale;
  final isSupported = AppLocalizations.supportedLocales.any((supported) => supported.languageCode == locale.languageCode);
  return lookupAppLocalizations(isSupported ? Locale(locale.languageCode) : const Locale('en'));
}

/// Runs [action] with a database in a background isolate (started by the system, e.g. by a notification button).
/// The database is shared with the app if it is running.
Future<void> runInBackground(Future<void> Function(AppDatabase db) action) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await action(db);
  } finally {
    await db.close();
  }
}
