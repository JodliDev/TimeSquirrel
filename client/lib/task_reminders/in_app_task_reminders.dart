import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../l10n/platform_localizations.dart';
import '../providers/timeblocks_provider.dart';
import 'desktop_task_reminders.dart';
import 'reminder.dart';
import 'task_reminders.dart';
import 'timeblock_reminders.dart';
import 'web/web_notifications.dart';

/// Whether the reminders are shown by [inAppTaskRemindersProvider]: on web and on desktop platforms,
/// where notifications can not be scheduled with the system
bool get usesInAppTaskReminders => kIsWeb || switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => true,
  _ => false,
};

/// The longest time to wait before looking for the next reminder again: reminders of recurring timeblocks are only listed
/// for a limited time ahead, and browsers do not support timers of more than 24 days
const _maxWait = Duration(days: 1);

/// More reminders than this at the same time are not shown
const _maxRemindersAtOnce = 50;

/// Shows the reminders of tasks and timeblocks while the app is running (on desktop platforms also while it is only in
/// the tray): a timer shows the notifications of the next reminders. Reminders that are due while the app is not running
/// are not shown. Browsers slow down timers of background tabs, so on web a reminder might be shown up to a minute late.
final inAppTaskRemindersProvider = Provider<void>((ref) {
  final db = ref.watch(AppDatabase.provider);
  Timer? timer;

  Future<void> scheduleNext() async {
    final now = clock.now();
    final upcoming = await listUpcomingReminders(db, now, limit: _maxRemindersAtOnce);
    if (!ref.mounted) return;
    final next = upcoming.firstOrNull;
    final wait = next?.time.difference(now);
    // Cancelled after loading the reminders, since several changes can be handled at the same time
    timer?.cancel();
    if (next == null || wait! > _maxWait) {
      timer = Timer(_maxWait, scheduleNext);
      return;
    }
    timer = Timer(wait, () async {
      for (final reminder in upcoming.where((reminder) => reminder.time == next.time)) {
        await _show(reminder);
      }
      if (ref.mounted) await scheduleNext();
    });
  }

  ref.listen(reminderTasksProvider, (_, __) => scheduleNext(), fireImmediately: true);
  ref.listen(allTimeblocksProvider, (_, __) => scheduleNext());
  ref.onDispose(() => timer?.cancel());
});

/// Asks for the permission to show the notifications of [inAppTaskRemindersProvider]
Future<void> requestInAppNotificationPermission() =>
    kIsWeb ? requestWebNotificationPermission() : requestDesktopNotificationPermission();

Future<void> _show(Reminder reminder) {
  if (!kIsWeb) return showDesktopReminder(reminder);
  return showWebNotification(
    title: reminder.title,
    body: reminder.body(lookupPlatformLocalizations()),
    tag: reminder.key,
  );
}
