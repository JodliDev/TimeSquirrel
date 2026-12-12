import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../floating_notification/mobile/mobile_notifications.dart' show initializeNotifications, notificationsPlugin, notificationIdOf;
import '../l10n/platform_localizations.dart';
import 'task_reminders.dart';

/// Notifications of the task reminders on desktop platforms (macOS, Windows and Linux),
/// shown by `inAppTaskRemindersProvider` while the app is running

/// Identifies the app for the notifications of Windows
const _windowsAppUserModelId = 'at.jodlidev.timesquirrel';
const _windowsGuid = '6f2b0c55-6f6b-4d6e-9a57-6f5e3b8b2c41';

/// Asks for the permission to show notifications (only needed on macOS)
Future<void> requestDesktopNotificationPermission() async {
  try {
    await _initialize();
    await notificationsPlugin
        .resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  } catch (error, stackTrace) {
    debugPrint('Could not request the notification permission: $error\n$stackTrace');
  }
}

Future<void> _initialize() {
  final l10n = lookupPlatformLocalizations();
  return initializeNotifications(
    InitializationSettings(
      macOS: const DarwinInitializationSettings(
        // Requested by requestDesktopNotificationPermission() when a reminder is set
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
      ),
      linux: LinuxInitializationSettings(defaultActionName: l10n.appTitle),
      windows: WindowsInitializationSettings(
        appName: l10n.appTitle,
        appUserModelId: _windowsAppUserModelId,
        guid: _windowsGuid,
      ),
    ),
    _onBackgroundResponse,
  );
}

Future<void> showDesktopTaskReminder(TaskReminder reminder) async {
  try {
    await _initialize();
    await notificationsPlugin.show(
      id: notificationIdOf(reminder.key),
      title: reminder.title,
      body: reminder.body(lookupPlatformLocalizations()),
      payload: reminder.key,
      notificationDetails: const NotificationDetails(
        macOS: DarwinNotificationDetails(presentSound: true),
        linux: LinuxNotificationDetails(),
        windows: WindowsNotificationDetails(),
      ),
    );
  } catch (error, stackTrace) {
    debugPrint('Could not show the reminder of a task: $error\n$stackTrace');
  }
}

/// Desktop notifications have no buttons, so nothing happens in the background
@pragma('vm:entry-point')
void _onBackgroundResponse(NotificationResponse response) {}
