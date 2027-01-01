import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../database/database.dart';
import '../../l10n/platform_localizations.dart';
import '../../providers/hide_floating_notification_provider.dart';
import '../../task_reminders/task_reminders.dart';
import '../../task_reminders/timeblock_reminders.dart';
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an iOS notification
bool get usesIosFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// iOS only keeps 64 scheduled notifications (a few are left for safety).
/// Shared by the floating notifications and the reminders of tasks and timeblocks
const _maxScheduledNotifications = 60;
const _threadIdentifier = 'floating_notification';
const _startCategoryId = 'floating_notification_start';
const _stopCategoryId = 'floating_notification_stop';
const _taskReminderCategoryId = 'task_reminder';
const _taskReminderThreadIdentifier = 'task_reminder';
/// Prefix of the key of the notification that asks to open the app (see [_refresh])
const _openAppKeyPrefix = 'open_app';
const _startRecordingActionId = 'start_recording';
const _stopRecordingActionId = 'stop_recording';
/// The keys of the scheduled notifications ([floatingNotificationKey] and [TaskReminder.key]),
/// and of the due reminders whose notification might still be shown
const _scheduledKey = 'floatingNotificationScheduled';

/// Keeps the notifications in sync with [floatingNotificationStateProvider] while the app is running.
///
/// iOS does not run the app in the background at a given time, so the notifications for the upcoming timeblock starts
/// are scheduled in advance. They are only added to the notification center, unless the timeblock has a reminder:
/// then the same notification is shown as a time sensitive banner with a sound (also during a focus mode),
/// so every timeblock only needs one of the limited scheduled notifications.
/// They are rescheduled whenever the app runs or a notification button is pressed.
/// The reminders of tasks are scheduled the same way (see [_refresh]).
/// iOS notifications can not stay on screen and can not be updated, so they only show the time a recording started.
final iosFloatingNotificationProvider = createFloatingNotificationSyncProvider(
  refresh: _refresh,
  requestPermission: requestIosNotificationPermission,
);

/// Asks for the permission to show notifications
Future<void> requestIosNotificationPermission() async {
  try {
    await _initialize();
    await notificationsPlugin
        .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, sound: true);
  } catch (error, stackTrace) {
    debugPrint('Could not request the notification permission: $error\n$stackTrace');
  }
}

Future<void> _initialize() {
  final l10n = lookupPlatformLocalizations();
  return initializeNotifications(
    InitializationSettings(
      iOS: DarwinInitializationSettings(
        // Requested by requestIosNotificationPermission() when it is needed
        requestAlertPermission: false,
        requestSoundPermission: false,
        requestBadgePermission: false,
        // The buttons run in the background (see _onNotificationResponse), without opening the app
        notificationCategories: [
          DarwinNotificationCategory(
            _startCategoryId,
            actions: [DarwinNotificationAction.plain(_startRecordingActionId, l10n.startRecording)],
          ),
          DarwinNotificationCategory(
            _stopCategoryId,
            actions: [DarwinNotificationAction.plain(_stopRecordingActionId, l10n.stopRecording)],
          ),
          DarwinNotificationCategory(
            _taskReminderCategoryId,
            actions: [DarwinNotificationAction.plain(markTaskDoneActionId, l10n.markTaskDone)],
          ),
        ],
      ),
    ),
    _onNotificationResponse,
  );
}

/// Shows the notification for the current state in [db] (if it was not shown already),
/// removes notifications that show something outdated, and schedules the notifications of the upcoming timeblocks
/// and the reminders of tasks and timeblocks.
///
/// iOS only keeps a limited number of scheduled notifications, so at most [_maxScheduledNotifications] are scheduled
/// (see [selectIosScheduledNotifications]). If there are more, one of them asks to open the app, which schedules the
/// following ones (iOS does not run the app in the background reliably).
Future<void> _refresh(AppDatabase db, FloatingNotificationState? state) => runSerialized('update the floating notification', () async {
  // Also called from background isolates, without the filter of floatingNotificationStateProvider
  final isHidden = await loadHideFloatingNotification(db);
  final active = isHidden ? null : state;
  await _initialize();
  final prefs = SharedPreferencesAsync();
  final now = clock.now();
  final l10n = lookupPlatformLocalizations();

  final lastScheduledList = await prefs.getStringList(_scheduledKey) ?? [];
  final newScheduledList = <String>[];
  if (active != null) {
    final key = floatingNotificationKey(active);
    if (!lastScheduledList.contains(key)) {
      await notificationsPlugin.show(
        id: notificationIdOf(key),
        title: active.project.name,
        body: _body(active),
        payload: key,
        notificationDetails: _details(active),
      );
    }
    newScheduledList.add(key);
  }

  // One more than fits, to notice if some are missing
  const limit = _maxScheduledNotifications + 1;
  final candidates = <IosScheduledNotification>[
    if (!isHidden)
      for (final occurrence in await listUpcomingTimeblocks(db, now, limit: limit, where: (block) => !block.showsReminder))
        IosScheduledNotification(
          time: occurrence.getStartDate(),
          key: floatingNotificationKey(occurrence),
          title: occurrence.project.name,
          body: _body(occurrence),
          details: _details(occurrence),
          isReminder: false,
        ),
    for (final reminder in await listUpcomingReminders(db, now, limit: limit))
      IosScheduledNotification(
        time: reminder.time,
        // The same key as the floating notification of the timeblock, which is not shown in addition
        key: reminder is TimeblockReminder ? floatingNotificationKey(reminder.occurrence) : reminder.key,
        title: reminder.title,
        body: reminder.body(l10n),
        details: reminder is TimeblockReminder ? _details(reminder.occurrence, isReminder: true) : _reminderDetails,
      ),
  ];
  final scheduled = selectIosScheduledNotifications(
    candidates,
    max: _maxScheduledNotifications,
    openApp: (time) => IosScheduledNotification(
      time: time,
      key: '$_openAppKeyPrefix|${time.millisecondsSinceEpoch}',
      title: l10n.appTitle,
      body: l10n.openAppToScheduleNotifications,
      details: _openAppDetails,
    ),
  );

  for (final notification in scheduled) {
    await notificationsPlugin.zonedSchedule(
      id: notificationIdOf(notification.key),
      // The absolute time is all that matters, so no time zone database is needed
      scheduledDate: tz.TZDateTime.from(notification.time, tz.UTC),
      title: notification.title,
      body: notification.body,
      payload: notification.key,
      notificationDetails: notification.details,
      androidScheduleMode: AndroidScheduleMode.inexact,
    );
    newScheduledList.add(notification.key);
  }
  // Reminders that are already shown stay in the notification center
  newScheduledList.addAll(await listDueTaskReminderKeys(db, now, lastScheduledList));
  for (final reminder in await listActiveTimeblockReminders(db, now)) {
    final key = floatingNotificationKey(reminder.occurrence);
    // Its button to start a recording is not needed anymore while the project is recorded
    final isRecorded = active != null && active.isRecording && active.project.syncIdHash == reminder.project.syncIdHash;
    if (!isRecorded && lastScheduledList.contains(key) && !newScheduledList.contains(key)) newScheduledList.add(key);
  }
  await prefs.setStringList(_scheduledKey, newScheduledList);

  final newScheduledSet = newScheduledList.toSet();
  for (final key in lastScheduledList) {
    if (!newScheduledSet.contains(key)) {
      await notificationsPlugin.cancel(id: notificationIdOf(key));
    }
  }

  if (kDebugMode) {
    debugPrint('old notifications: $lastScheduledList,\nnew notifications: $newScheduledList');
  }
});

/// A notification that is scheduled by [_refresh]
@visibleForTesting
class IosScheduledNotification {
  final DateTime time;
  final String key;
  final String title;
  final String? body;
  final NotificationDetails details;

  /// Whether the user asked for it, unlike the silent floating notification of a timeblock
  final bool isReminder;

  const IosScheduledNotification({required this.time, required this.key, required this.title, required this.body, this.details = const NotificationDetails(), this.isReminder = true});
}

/// At most [max] of [candidates], sorted by time. If there are more, the soonest reminders and the soonest floating
/// notifications are selected. Both can use about half of the places, and the ones the other kind does not need:
/// floating notifications are scheduled for all timeblocks, so they could take the places of all later reminders.
/// One place is taken by the notification [openApp] creates, which asks to open the app (so the following ones are
/// scheduled). It is shown a minute after the last notification before the first one that is missing.
@visibleForTesting
List<IosScheduledNotification> selectIosScheduledNotifications(
  List<IosScheduledNotification> candidates, {
  required int max,
  required IosScheduledNotification Function(DateTime time) openApp,
}) {
  int byTime(IosScheduledNotification a, IosScheduledNotification b) => a.time.compareTo(b.time);
  final sorted = [...candidates]..sort(byTime);
  if (sorted.length <= max) return sorted;

  final places = max - 1;
  final reminders = sorted.where((notification) => notification.isReminder).toList();
  final floating = sorted.where((notification) => !notification.isReminder).toList();
  final reminderCount = min<int>(reminders.length, places - min<int>(floating.length, places ~/ 2));
  final floatingCount = min<int>(floating.length, places - reminderCount);
  final selected = [...reminders.take(reminderCount), ...floating.take(floatingCount)]..sort(byTime);

  final firstMissing = [...reminders.skip(reminderCount), ...floating.skip(floatingCount)].reduce((a, b) => byTime(a, b) <= 0 ? a : b);
  final lastBefore = selected.where((notification) => byTime(notification, firstMissing) <= 0).lastOrNull;
  if (lastBefore != null) selected.add(openApp(lastBefore.time.add(const Duration(minutes: 1))));
  return selected..sort(byTime);
}

const _reminderDetails = NotificationDetails(
  iOS: DarwinNotificationDetails(
    interruptionLevel: InterruptionLevel.timeSensitive,
    presentBanner: true,
    presentAlert: true,
    presentList: true,
    presentSound: true,
    presentBadge: false,
    threadIdentifier: _taskReminderThreadIdentifier,
    categoryIdentifier: _taskReminderCategoryId,
  ),
);

/// Only added to the notification center, without lighting up the screen
const _openAppDetails = NotificationDetails(
  iOS: DarwinNotificationDetails(
    interruptionLevel: InterruptionLevel.passive,
    presentBanner: false,
    presentAlert: false,
    presentList: true,
    presentSound: false,
    presentBadge: false,
  ),
);

/// Updates the notifications after [db] was changed outside of the app (e.g. by a home screen widget)
Future<void> refreshIosFloatingNotification(AppDatabase db) async =>
    _refresh(db, await getActiveNotification(now: clock.now(), db: db));

String? _body(FloatingNotificationState state) {
  final recording = state.recording;
  final description = state.getDescription();
  final lines = [
    if (description != null && description.isNotEmpty) description,
    if (recording != null) lookupPlatformLocalizations().recordingSince(DateFormat.Hm().format(recording.startDateTime)),
  ];
  return lines.isEmpty ? null : lines.join('\n');
}

/// With [isReminder], it is shown as a banner with a sound. Otherwise it is only added to the notification center, without
/// lighting up the screen: it is caused by the user (e.g. by starting a recording) or by a timeblock without a reminder
NotificationDetails _details(FloatingNotificationState state, {bool isReminder = false}) {
  return NotificationDetails(
    iOS: DarwinNotificationDetails(
      interruptionLevel: isReminder ? InterruptionLevel.timeSensitive : InterruptionLevel.passive,
      presentBanner: isReminder,
      presentAlert: isReminder,
      presentList: true,
      presentSound: isReminder,
      presentBadge: false,
      threadIdentifier: _threadIdentifier,
      categoryIdentifier: state.isRecording ? _stopCategoryId : _startCategoryId,
    ),
  );
}

/// Starts or stops the recording, or marks a task as done when a button of a notification is pressed
/// (also while the app is not running)
@pragma('vm:entry-point')
Future<void> _onNotificationResponse(NotificationResponse response) async {
  final actionId = response.actionId;

  if (actionId == markTaskDoneActionId) {
    await onTaskReminderResponse(response.payload, (db, state) => _refresh(db, state));
    return;
  }

  if (actionId != _startRecordingActionId && actionId != _stopRecordingActionId) {
    return;
  }
  await onNotificationResponse(response.payload, (db, state) => _refresh(db, state));
}
