import 'package:clock/clock.dart';
import 'dart:async';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../database/database.dart';
import '../../l10n/platform_localizations.dart';
import '../floating_notification_provider.dart';
import 'mobile_notifications.dart';

/// Whether the floating notification is shown as an ongoing Android notification
bool get usesAndroidFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _floatingNotificationId = 1;
const _nextFloatingNotificationAlarmId = 1;
const _channelId = 'floating_notification';
const _toggleRecordingActionId = 'toggle_recording';
/// [floatingNotificationKey] of the notification the user dismissed
const _lastShownNotificationKey = 'lastShownFloatingNotification';

/// Keeps the ongoing notification in sync with [floatingNotificationStateProvider] while the app is running.
/// While it is not running, an alarm (see [_onAlarm]) updates the notification when the next timeblock starts or ends.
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
Future<void> _refresh(AppDatabase db, FloatingNotificationState? active) => runSerialized('update the floating notification', () async {
  await _initialize();
  final now = clock.now();
  final lastNotificationKey = await SharedPreferencesAsync().getString(_lastShownNotificationKey);

  if (active != null) {
    final activeKey = floatingNotificationKey(active);

    if (activeKey != lastNotificationKey) {
      await _show(active);
    }
  }
  else if (lastNotificationKey != null) {
    await notificationsPlugin.cancel(id: _floatingNotificationId);
    await SharedPreferencesAsync().remove(_lastShownNotificationKey);
  }

  final next = await getNextNotification(db, now);
  if (next != null) {
    // Inexact, so it might run a few minutes late while the device is idle
    await AndroidAlarmManager.oneShotAt(
      next.getStartDate(),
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
});

/// Updates the notification after [db] was changed outside of the app (e.g. by a home screen widget)
Future<void> refreshAndroidFloatingNotification(AppDatabase db) async =>
    _refresh(db, await getActiveNotification(now: clock.now(), db: db));

Future<FloatingNotificationState?> getNextNotification(AppDatabase db, DateTime now) async {
  final timeblock = await db.timeblockDao.getNextTimeblock(now);
  if (timeblock != null && timeblock.hasFloatingNotification) {
    // The project can be missing while it is still being synced
    final project = await db.projectDao.getProjectBySyncIdHash(timeblock.projectHashId);
    if (project != null) {
      return FloatingNotificationState(day: now, project: project, timeblock: timeblock);
    }
  }

  return null;
}

Future<void> _show(FloatingNotificationState state) async {
  final l10n = lookupPlatformLocalizations();
  final key = floatingNotificationKey(state);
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
        when: recording?.startDateTime.millisecondsSinceEpoch,
        usesChronometer: recording != null,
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

  await SharedPreferencesAsync().setString(_lastShownNotificationKey, key);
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

/// Starts or stops the recording when the button of the notification is pressed (also while the app is not running).
/// Remembers when the user dismissed the notification, so it is not shown again with the same content.
@pragma('vm:entry-point')
Future<void> _onNotificationResponse(NotificationResponse response) async {
  if (response.actionId == _toggleRecordingActionId) {
    await onNotificationResponse(response.payload, (db, state) => _refresh(db, state));
  }
}
