import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../floating_notification/mobile/mobile_notifications.dart';
import 'in_app_task_reminders.dart';

/// Asks for the permission to show notifications, if the platform needs one for task reminders
/// (iOS discards notifications that are scheduled before the permission was granted)
Future<void> requestTaskReminderPermission() async {
  if (usesInAppTaskReminders) {
    await requestInAppNotificationPermission();
  } else {
    await requestFloatingNotificationPermission();
  }
}

/// [requestTaskReminderPermission] (replaced in tests, where the platform channels do not answer)
final taskReminderPermissionProvider = Provider<Future<void> Function()>((ref) => requestTaskReminderPermission);
