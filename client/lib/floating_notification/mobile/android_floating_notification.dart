import 'package:clock/clock.dart';
import 'dart:async';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../database/database.dart';
import '../../l10n/platform_localizations.dart';
import '../../providers/hide_floating_notification_provider.dart';
import '../../task_reminders/reminder.dart';
import '../../task_reminders/task_reminders.dart';
import '../../task_reminders/timeblock_reminders.dart';
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an ongoing Android notification
bool get usesAndroidFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _floatingNotificationId = 1;
const _nextFloatingNotificationAlarmId = 1;
const _channelId = 'floating_notification';
const _toggleRecordingActionId = 'toggle_recording';
/// [_shownKey] of the notification that is shown
const _lastShownNotificationKey = 'lastShownFloatingNotification';
const _taskReminderChannelId = 'task_reminders';
const _timeblockReminderChannelId = 'timeblock_reminders';
/// The [Reminder.key]s of the scheduled reminders, and of the due ones whose notification might still be shown
const _scheduledRemindersKey = 'taskRemindersScheduled';
/// Android allows hundreds of scheduled alarms, but there is no need to schedule reminders far ahead
const _maxScheduledReminders = 100;

/// Keeps the ongoing notification in sync with [floatingNotificationStateProvider] while the app is running.
/// While it is not running, an alarm (see [_onAlarm]) updates the notification when the next timeblock starts or ends.
/// The notification of a timeblock also removes itself when the timeblock ends (see [_show]), as the alarm is inexact.
/// Also schedules the reminders of tasks and timeblocks (see [_scheduleReminders]).
final androidFloatingNotificationProvider = createFloatingNotificationSyncProvider(
  refresh: _refresh,
  requestPermission: requestAndroidNotificationPermission,
);

/// Asks for the permission to show notifications (Android 13 and newer)
Future<void> requestAndroidNotificationPermission() async {
  try {
    await _initialize();
    await notificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  } catch (error, stackTrace) {
    debugPrint('Could not request the notification permission: $error\n$stackTrace');
  }
}

bool _isAlarmManagerInitialized = false;

Future<void> _initialize() async {
  if (!_isAlarmManagerInitialized) {
    await AndroidAlarmManager.initialize();
    _isAlarmManagerInitialized = true;
  }
  await initializeNotifications(
    const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_notification')),
    _onNotificationResponse,
  );
}

/// Shows, updates or removes the notification according to the current state in [db] and schedules the next alarm.
Future<void> _refresh(AppDatabase db, FloatingNotificationState? state) => runSerialized('update the floating notification', () async {
  // Also called from background isolates, without the filter of floatingNotificationStateProvider
  final isHidden = await loadHideFloatingNotification(db);
  final active = isHidden ? null : state;
  await _initialize();
  final now = clock.now();
  final lastNotificationKey = await SharedPreferencesAsync().getString(_lastShownNotificationKey);

  if (active != null) {
    if (_shownKey(active) != lastNotificationKey) {
      await _show(active, now);
    }
  }
  else if (lastNotificationKey != null) {
    await notificationsPlugin.cancel(id: _floatingNotificationId);
    await SharedPreferencesAsync().remove(_lastShownNotificationKey);
  }

  final reminders = await listUpcomingReminders(db, now, limit: _maxScheduledReminders);
  // Also needed for the reminders of recurring timeblocks, which are only scheduled for a limited time ahead
  final needsAlarm = !isHidden || reminders.any((reminder) => reminder is TimeblockReminder);
  final next = needsAlarm ? await nextFloatingNotificationChange(db, now) : null;
  if (next != null) {
    // Inexact, so it might run a few minutes late while the device is idle
    await AndroidAlarmManager.oneShotAt(
      next,
      _nextFloatingNotificationAlarmId,
      _onAlarm,
      allowWhileIdle: true,
      wakeup: true,
      rescheduleOnReboot: true,
    );
  }
  else {
    await AndroidAlarmManager.cancel(_nextFloatingNotificationAlarmId);
  }

  await _scheduleReminders(db, now, reminders);
});

/// Schedules the notifications of the upcoming [reminders], and cancels the ones that are outdated
/// (reminders that are already shown stay, see [listDueTaskReminderKeys] and [listActiveTimeblockReminderKeys]).
/// All of them are scheduled again every time (replacing the scheduled ones), since a force stop removes them.
/// They are inexact, so they might be shown a few minutes late while the device is idle.
Future<void> _scheduleReminders(AppDatabase db, DateTime now, List<Reminder> reminders) async {
  final prefs = SharedPreferencesAsync();
  final l10n = lookupPlatformLocalizations();
  final lastScheduled = (await prefs.getStringList(_scheduledRemindersKey) ?? const <String>[]).toSet();

  for (final reminder in reminders) {
    final isTask = reminder is TaskReminder;
    await notificationsPlugin.zonedSchedule(
      id: notificationIdOf(reminder.key),
      // The absolute time is all that matters, so no time zone database is needed
      scheduledDate: tz.TZDateTime.from(reminder.time, tz.UTC),
      title: reminder.title,
      body: reminder.body(l10n),
      payload: reminder.key,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          isTask ? _taskReminderChannelId : _timeblockReminderChannelId,
          isTask ? l10n.taskRemindersChannel : l10n.timeblockRemindersChannel,
          channelDescription: isTask ? l10n.taskRemindersChannelDescription : l10n.timeblockRemindersChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          color: reminder.project?.color,
          // Removed when the timeblock ends
          timeoutAfter: reminder is TimeblockReminder ? reminder.endTime.difference(reminder.time).inMilliseconds : null,
          actions: [
            if (isTask) AndroidNotificationAction(markTaskDoneActionId, l10n.markTaskDone, cancelNotification: true),
          ],
        ),
      ),
    );
  }

  final newScheduled = [
    for (final reminder in reminders) reminder.key,
    ...await listDueTaskReminderKeys(db, now, lastScheduled),
    ...await listActiveTimeblockReminderKeys(db, now, lastScheduled),
  ];
  final newScheduledSet = newScheduled.toSet();
  for (final key in lastScheduled) {
    if (!newScheduledSet.contains(key)) {
      await notificationsPlugin.cancel(id: notificationIdOf(key));
    }
  }
  await prefs.setStringList(_scheduledRemindersKey, newScheduled);
}

/// Updates the notification after [db] was changed outside of the app (e.g. by a home screen widget)
Future<void> refreshAndroidFloatingNotification(AppDatabase db) async =>
    _refresh(db, await getActiveNotification(now: clock.now(), db: db));

/// Identifies what the notification shows, including when it removes itself
/// (so it is shown again with a new timeout if the end of its timeblock is changed)
String _shownKey(FloatingNotificationState state) =>
    '${floatingNotificationKey(state)}|${state.getEndDate()?.millisecondsSinceEpoch ?? ''}';

/// Shows the notification of [state]. The notification of a timeblock is removed by the system when the timeblock ends
/// (an alarm would be inexact while the device is idle).
Future<void> _show(FloatingNotificationState state, DateTime now) async {
  final l10n = lookupPlatformLocalizations();
  final key = floatingNotificationKey(state);
  final end = state.getEndDate();
  final recording = state.recording;
  final description = state.getDescription();
  await notificationsPlugin.show(
    id: _floatingNotificationId,
    title: state.project.name,
    body: description == null || description.isEmpty ? null : description,
    payload: key,
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        l10n.floatingNotificationChannel,
        channelDescription: l10n.floatingNotificationChannelDescription,
        // Low importance would collapse it into the "Silent" section, hiding the start / stop button
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        category: AndroidNotificationCategory.stopwatch,
        ongoing: true,
        autoCancel: false,
        onlyAlertOnce: true,
        silent: true,
        // A running recording is shown as a "Live Update" in the status bar on Android 16 and newer
        requestPromotedOngoing: recording != null,
        dismissIsolate: NotificationDismissedIsolate.background,
        color: state.project.color,
        showWhen: recording != null,
        when: recording?.timerStartDateTime.millisecondsSinceEpoch,
        usesChronometer: recording != null,
        timeoutAfter: end?.difference(now).inMilliseconds,
        actions: [
          AndroidNotificationAction(
            _toggleRecordingActionId,
            recording != null ? l10n.stopRecording : l10n.startRecording,
            cancelNotification: false,
          ),
        ],
      ),
    ),
  );

  await SharedPreferencesAsync().setString(_lastShownNotificationKey, _shownKey(state));
}

/// Updates the notification when a timeblock starts or ends while the app is not running
@pragma('vm:entry-point')
Future<void> _onAlarm() => runInBackground((db) async {
  // The app normally does this when it starts, so a recording that is still running shows its time of today
  await db.recordingDao.splitOpenRecordingsSpanningMidnight();
  final now = clock.now();
  final state = await getActiveNotification(now: now, db: db);
  await _refresh(db, state);
});

/// Starts or stops the recording when the button of the notification is pressed, or marks a task as done when the
/// button of a reminder is pressed (also while the app is not running).
/// Remembers when the user dismissed the notification, so it is not shown again with the same content.
@pragma('vm:entry-point')
Future<void> _onNotificationResponse(NotificationResponse response) async {
  if (response.actionId == _toggleRecordingActionId) {
    await onNotificationResponse(response.payload, (db, state) => _refresh(db, state));
  } else if (response.actionId == markTaskDoneActionId) {
    await onTaskReminderResponse(response.payload, (db, state) => _refresh(db, state));
  }
}
