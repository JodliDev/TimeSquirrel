import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../database/database.dart';
import '../../methods.dart';
import '../../l10n/platform_localizations.dart';
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an iOS notification
bool get usesIosFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// The notification shown right away (e.g. when a recording starts).
/// Scheduled notifications get an id derived from their time and content (see [_scheduledNotificationId]).
const _currentNotificationId = 1;
/// iOS only keeps the 64 notifications that were scheduled last
const _maxScheduledNotifications = 60;
const _threadIdentifier = 'floating_notification';
const _startCategoryId = 'floating_notification_start';
const _stopCategoryId = 'floating_notification_stop';
const _startRecordingActionId = 'start_recording';
const _stopRecordingActionId = 'stop_recording';
/// [floatingNotificationKey] of the content that was last shown, so it is not shown again (e.g. after it was dismissed)
const _shownKey = 'floatingNotificationShown';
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

/// Shows the notification for the current state in [db] (if it was not shown already),
/// removes notifications that show something outdated, and schedules the notifications of the upcoming timeblocks.
Future<void> _refresh(AppDatabase db) => runSerialized('update the floating notification', () async {
  await _initialize();
  final prefs = SharedPreferencesAsync();
  final now = DateTime.now();
  final state = await loadFloatingNotificationState(db, now);
  final currentKey = state == null ? null : floatingNotificationKey(state, now);

  // A scheduled notification of the current state counts as shown, even if the user dismissed it already
  var shownKey = await prefs.getString(_shownKey);
  for (final entry in await prefs.getStringList(_scheduledKey) ?? <String>[]) {
    final separator = entry.indexOf('|');
    final time = int.tryParse(entry.substring(0, separator < 0 ? 0 : separator));
    if (time != null && entry.substring(separator + 1) == currentKey && time <= now.millisecondsSinceEpoch) {
      shownKey = currentKey;
    }
  }

  // Notifications in the notification center that show something else are outdated
  var isDelivered = false;
  for (final notification in await notificationsPlugin.getActiveNotifications()) {
    final id = notification.id;
    if (id == null) {
      continue;
    }
    if (notification.payload == currentKey && !isDelivered) {
      isDelivered = true;
    } else {
      await notificationsPlugin.cancel(id: id);
    }
  }

  if (state != null && currentKey != null && !isDelivered && currentKey != shownKey) {
    await notificationsPlugin.show(
      id: _currentNotificationId,
      title: state.project.name,
      body: _body(state),
      payload: currentKey,
      notificationDetails: _details(state, scheduled: false),
    );
  }
  if (currentKey != null) {
    await prefs.setString(_shownKey, currentKey);
  }

  // Scheduled notifications that have not appeared yet are replaced, as the timeblocks might have changed.
  // (Removing a notification by its id would also remove a delivered notification with the same id,
  // which is why scheduled notifications get ids that are unique to their time and content.)
  for (final pending in await notificationsPlugin.pendingNotificationRequests()) {
    await notificationsPlugin.cancel(id: pending.id);
  }
  final upcoming = await loadUpcomingFloatingNotifications(db, now, limit: _maxScheduledNotifications);
  final scheduled = <String>[];
  for (final notification in upcoming) {
    final key = floatingNotificationKey(notification.state, notification.time);
    final entry = '${notification.time.millisecondsSinceEpoch}|$key';
    await notificationsPlugin.zonedSchedule(
      id: _scheduledNotificationId(entry),
      // The absolute time is all that matters, so no time zone database is needed
      scheduledDate: tz.TZDateTime.from(notification.time, tz.UTC),
      title: notification.state.project.name,
      body: _body(notification.state),
      payload: key,
      notificationDetails: _details(notification.state, scheduled: true),
      androidScheduleMode: AndroidScheduleMode.inexact,
    );
    scheduled.add(entry);
  }
  await prefs.setStringList(_scheduledKey, scheduled);
});

/// A positive id (other than [_currentNotificationId]) derived from [entry] with the 32 bit FNV-1a hash
/// (String.hashCode is not guaranteed to stay the same between app starts)
int _scheduledNotificationId(String entry) {
  var hash = 0x811c9dc5;
  for (final unit in entry.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return (hash & 0x3fffffff) + _currentNotificationId + 1;
}

String? _body(FloatingNotificationState state) {
  final recording = state.recording;
  final description = state.description;
  final lines = [
    if (description != null && description.isNotEmpty) description,
    if (recording != null) lookupPlatformLocalizations().recordingSince(formatTime(TimeOfDay.fromDateTime(recording.startDateTime))),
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
  await runInBackground((db) async {
    final state = await loadFloatingNotificationState(db, DateTime.now());
    // The notification might be outdated (e.g. the recording was already stopped in the app)
    if (state != null && state.isRecording == (actionId == _stopRecordingActionId)) {
      await state.toggleRecording(db.recordingDao);
    }
    await _refresh(db);
  });
}
