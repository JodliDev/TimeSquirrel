import 'package:clock/clock.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:time_squirrel_client/database/timeblock/timeblock_dao.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../database/database.dart';
import '../../methods.dart';
import '../../l10n/platform_localizations.dart';
import '../../task_reminders/task_reminders.dart';
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an iOS notification
bool get usesIosFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// iOS only keeps 64 scheduled notifications (a few are left for safety).
/// Shared by the floating notifications and the task reminders
const _maxScheduledNotifications = 60;
const _maxDaysToLookAhead = 60;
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
/// are scheduled in advance (as time sensitive notifications that are also shown during a focus mode).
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

Future<List<FloatingNotificationState>> _listFloatingNotifications(AppDatabase db, DateTime now) async {
  final projects = {for (final project in await db.projectDao.getAllProjects()) project.syncIdHash: project};
  final upcoming = <FloatingNotificationState>[];
  final startOfDay = normalizeDate(now);
  final nowTime = TimeOfDay.fromDateTime(now);

  for (var dayOffset = 0; dayOffset <= _maxDaysToLookAhead && upcoming.length < _maxScheduledNotifications; dayOffset++) {
    final day = addDays(startOfDay, dayOffset);
    // Remember: selectTimeblocksForDay already sorts the timeblocks by start_time, doing most of the work for us already
    var timeblocks = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
    if (dayOffset == 0) { // iteration is for today so we only need the entries later that day:
      timeblocks = timeblocks.where((block) => block.startTime.isAfter(nowTime)).toList();
    }
    if (!timeblocks.any((block) => block.hasFloatingNotification)) {
      continue;
    }

    for (final Timeblock timeblock in timeblocks) {
      // The project can be missing while it is still being synced
      final project = projects[timeblock.projectHashId];
      if(!timeblock.hasFloatingNotification || project == null) {
        continue;
      }
      upcoming.add(FloatingNotificationState(day: day, project: project, timeblock: timeblock));
    }
  }
  return upcoming;
}

/// Shows the notification for the current state in [db] (if it was not shown already),
/// removes notifications that show something outdated, and schedules the notifications of the upcoming timeblocks
/// and task reminders.
///
/// iOS only keeps a limited number of scheduled notifications, so only the [_maxScheduledNotifications] soonest
/// (of both kinds together) are scheduled. If there are more, the last one asks to open the app, which schedules the
/// following ones (iOS does not run the app in the background reliably).
Future<void> _refresh(AppDatabase db, FloatingNotificationState? state) => runSerialized('update the floating notification', () async {
  // Also called from background isolates, without the filter of floatingNotificationStateProvider
  final active = await withoutHiddenRecording(db, state);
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
        notificationDetails: _details(active, scheduled: false),
      );
    }
    newScheduledList.add(key);
  }

  final candidates = <IosScheduledNotification>[
    for (final notification in await _listFloatingNotifications(db, now))
      IosScheduledNotification(
        time: notification.getStartDate(),
        key: floatingNotificationKey(notification),
        title: notification.project.name,
        body: _body(notification),
        details: _details(notification, scheduled: true),
      ),
    for (final reminder in await listUpcomingTaskReminders(db, now, limit: _maxScheduledNotifications))
      IosScheduledNotification(time: reminder.time, key: reminder.key, title: reminder.title, body: reminder.body(l10n), details: _reminderDetails),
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

  const IosScheduledNotification({required this.time, required this.key, required this.title, required this.body, this.details = const NotificationDetails()});
}

/// The [max] soonest of [candidates] (floating notifications and task reminders together), sorted by time.
/// If there are more, the last place is taken by the notification [openApp] creates for a minute after the
/// notification before it, which asks to open the app (so the following ones are scheduled).
@visibleForTesting
List<IosScheduledNotification> selectIosScheduledNotifications(
  List<IosScheduledNotification> candidates, {
  required int max,
  required IosScheduledNotification Function(DateTime time) openApp,
}) {
  final sorted = [...candidates]..sort((a, b) => a.time.compareTo(b.time));
  if (sorted.length <= max) return sorted;
  final scheduled = sorted.sublist(0, max - 1);
  if (scheduled.isNotEmpty) scheduled.add(openApp(scheduled.last.time.add(const Duration(minutes: 1))));
  return scheduled;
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

NotificationDetails _details(FloatingNotificationState state, {required bool scheduled}) {
  return NotificationDetails(
    iOS: DarwinNotificationDetails(
      // A notification shown right away is caused by the user (e.g. by starting a recording),
      // so it is only added to the notification center, without lighting up the screen
      interruptionLevel: scheduled ? InterruptionLevel.timeSensitive : InterruptionLevel.passive,
      // While the app is open, only the start of a timeblock is shown as a banner
      presentBanner: scheduled,
      presentAlert: scheduled,
      presentList: true,
      presentSound: false,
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
