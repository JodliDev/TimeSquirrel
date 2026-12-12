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
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an iOS notification
bool get usesIosFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// iOS only keeps the 64 notifications that were scheduled last
const _maxScheduledNotifications = 60;
const _maxDaysToLookAhead = 60;
const _threadIdentifier = 'floating_notification';
const _startCategoryId = 'floating_notification_start';
const _stopCategoryId = 'floating_notification_stop';
const _startRecordingActionId = 'start_recording';
const _stopRecordingActionId = 'stop_recording';
/// The scheduled notifications as `<time in milliseconds>|<floatingNotificationKey>`
const _scheduledKey = 'floatingNotificationScheduled';

/// Keeps the notifications in sync with [floatingNotificationStateProvider] while the app is running.
///
/// iOS does not run the app in the background at a given time, so the notifications for the upcoming timeblock starts
/// are scheduled in advance (as time sensitive notifications that are also shown during a focus mode).
/// They are rescheduled whenever the app runs or a notification button is pressed.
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
/// removes notifications that show something outdated, and schedules the notifications of the upcoming timeblocks.
Future<void> _refresh(AppDatabase db, FloatingNotificationState? active) => runSerialized('update the floating notification', () async {
  await _initialize();
  final prefs = SharedPreferencesAsync();
  final now = clock.now();

  final lastScheduledList = await prefs.getStringList(_scheduledKey) ?? [];
  final newScheduledList = <String>[];
  if (active != null) {
    final key = floatingNotificationKey(active);
    if (!lastScheduledList.contains(key)) {
      await notificationsPlugin.show(
        id: _scheduledNotificationId(key),
        title: active.project.name,
        body: _body(active),
        payload: key,
        notificationDetails: _details(active, scheduled: false),
      );
    }
    newScheduledList.add(key);
  }

  final upcoming = await _listFloatingNotifications(db, now);
  for (final notification in upcoming) {
    final key = floatingNotificationKey(notification);
    await notificationsPlugin.zonedSchedule(
      id: _scheduledNotificationId(key),
      // The absolute time is all that matters, so no time zone database is needed
      scheduledDate: tz.TZDateTime.from(notification.getStartDate(), tz.UTC),
      title: notification.project.name,
      body: _body(notification),
      payload: key,
      notificationDetails: _details(notification, scheduled: true),
      androidScheduleMode: AndroidScheduleMode.inexact,
    );
    newScheduledList.add(key);
  }
  await prefs.setStringList(_scheduledKey, newScheduledList);

  final newScheduledSet = newScheduledList.toSet(); // We expect about 60 entries. So I think it is worth casting to a Set first?
  for (final key in lastScheduledList) {
    if (!newScheduledSet.contains(key)) {
      await notificationsPlugin.cancel(id: _scheduledNotificationId(key));
    }
  }

  if (kDebugMode) {
    debugPrint('old notifications: $lastScheduledList,\nnew notifications: $newScheduledList,\nids: ${newScheduledSet.map((e) => _scheduledNotificationId(e).toString())}');
  }
});

/// Updates the notifications after [db] was changed outside of the app (e.g. by a home screen widget)
Future<void> refreshIosFloatingNotification(AppDatabase db) async =>
    _refresh(db, await getActiveNotification(now: clock.now(), db: db));

/// A positive id derived from [entry] with the 32 bit FNV-1a hash
/// (String.hashCode is not guaranteed to stay the same between app starts)
int _scheduledNotificationId(String entry) {
  var hash = 0x811c9dc5;
  for (final unit in entry.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return (hash & 0x3fffffff) + 1;
}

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

/// Starts or stops the recording when a button of a notification is pressed (also while the app is not running)
@pragma('vm:entry-point')
Future<void> _onNotificationResponse(NotificationResponse response) async {
  final actionId = response.actionId;

  if (actionId != _startRecordingActionId && actionId != _stopRecordingActionId) {
    return;
  }
  await onNotificationResponse(response.payload, (db, state) => _refresh(db, state));
}
