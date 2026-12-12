import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/platform_localizations.dart';
import 'desktop_task_reminders.dart';
import 'task_reminders.dart';
import 'web/web_notifications.dart';

/// Whether the task reminders are shown by [inAppTaskRemindersProvider]: on web and on desktop platforms,
/// where notifications can not be scheduled with the system
bool get usesInAppTaskReminders => kIsWeb || switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// Shows the task reminders while the app is running (on desktop platforms also while it is only in the tray):
/// a timer shows the notification of the next reminder. Reminders that are due while the app is not running are not
/// shown. Browsers slow down timers of background tabs, so on web a reminder might be shown up to a minute late.
final inAppTaskRemindersProvider = Provider<void>((ref) {
  final db = ref.watch(AppDatabase.provider);
  Timer? timer;

  Future<void> scheduleNext() async {
    timer?.cancel();
    final now = clock.now();
    final next = (await listUpcomingTaskReminders(db, now, limit: 1)).firstOrNull;
    if (next == null) return;
    timer = Timer(next.time.difference(now), () async {
      await _show(next);
      await scheduleNext();
    });
  }

  ref.listen(reminderTasksProvider, (_, __) => scheduleNext(), fireImmediately: true);
  ref.onDispose(() => timer?.cancel());
});

/// Asks for the permission to show the notifications of [inAppTaskRemindersProvider]
Future<void> requestInAppNotificationPermission() =>
    kIsWeb ? requestWebNotificationPermission() : requestDesktopNotificationPermission();

Future<void> _show(TaskReminder reminder) {
  if (!kIsWeb) return showDesktopTaskReminder(reminder);
  return showWebNotification(
    title: reminder.title,
    body: reminder.body(lookupPlatformLocalizations()),
    tag: reminder.key,
  );
}
