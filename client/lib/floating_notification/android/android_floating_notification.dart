import 'dart:async';
import 'dart:ui';

import 'package:android_alarm_manager_plus/android_alarm_manager_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../database/database.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/timeblocks_provider.dart';
import '../floating_notification_provider.dart';

/// Whether the floating notification is shown as an ongoing Android notification
bool get usesAndroidFloatingNotification => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

const _notificationId = 1;
const _alarmId = 1;
const _channelId = 'floating_notification';
const _toggleRecordingActionId = 'toggle_recording';
/// [_stateKey] of the notification the user dismissed
const _dismissedKey = 'floatingNotificationDismissed';

final _plugin = FlutterLocalNotificationsPlugin();

/// Keeps the ongoing notification in sync with [floatingNotificationStateProvider] while the app is running.
/// While it is not running, an alarm (see [_onAlarm]) updates the notification when the next timeblock starts or ends.
final androidFloatingNotificationProvider = Provider<void>((ref) {
  final db = ref.watch(AppDatabase.provider);
  ref.listen(floatingNotificationStateProvider, (_, state) {
    // A recording also shows the notification, so the permission is not only requested in the timeblock dialog
    if (state != null && !_requestedPermission) {
      _requestedPermission = true;
      requestAndroidNotificationPermission();
    }
    _refresh(db);
  }, fireImmediately: true);
  // The next alarm depends on all timeblocks (not only on the current state)
  ref.listen(allTimeblocksProvider, (_, __) => _refresh(db));
});

bool _requestedPermission = false;

/// Asks for the permission to show notifications (Android 13 and newer)
Future<void> requestAndroidNotificationPermission() async {
  try {
    await _initialize();
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  } catch (error, stackTrace) {
    debugPrint('Could not request the notification permission: $error\n$stackTrace');
  }
}

bool _isInitialized = false;

Future<void> _initialize() async {
  if (_isInitialized) {
    return;
  }
  await AndroidAlarmManager.initialize();
  await _plugin.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('@drawable/ic_notification')),
    onDidReceiveBackgroundNotificationResponse: _onNotificationResponse,
  );
  _isInitialized = true;
}

Future<void> _pendingRefresh = Future.value();

/// Shows, updates or removes the notification according to the current state in [db] and schedules the next alarm.
/// Calls are run one after another, so an older state never replaces a newer one.
Future<void> _refresh(AppDatabase db) {
  return _pendingRefresh = _pendingRefresh.then((_) async {
    try {
      await _initialize();
      final now = DateTime.now();
      final state = await loadFloatingNotificationState(db, now);
      // A dismissed notification is only shown again once it shows something else
      final dismissedKey = await SharedPreferencesAsync().getString(_dismissedKey);
      if (state == null || _stateKey(state, now) == dismissedKey) {
        await _plugin.cancel(id: _notificationId);
      } else {
        await _show(state);
      }

      final nextChange = await loadNextFloatingNotificationChange(db, now);
      if (nextChange == null) {
        await AndroidAlarmManager.cancel(_alarmId);
      } else {
        // Inexact, so it might run a few minutes late while the device is idle
        await AndroidAlarmManager.oneShotAt(
          nextChange,
          _alarmId,
          _onAlarm,
          allowWhileIdle: true,
          wakeup: true,
          rescheduleOnReboot: true,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('Could not update the floating notification: $error\n$stackTrace');
    }
  });
}

Future<void> _show(FloatingNotificationState state) async {
  final l10n = _lookupLocalizations();
  final recording = state.recording;
  final description = state.description;
  await _plugin.show(
    id: _notificationId,
    title: state.project.name,
    body: description == null || description.isEmpty ? null : description,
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
}

/// Identifies what a notification shows, to detect whether a dismissed notification would show something else
String _stateKey(FloatingNotificationState state, DateTime now) {
  final day = '${now.year}-${now.month}-${now.day}';
  return [day, state.project.id, state.recording?.id ?? '', state.description ?? ''].join('|');
}

/// There is no BuildContext in background isolates, so the localizations are looked up from the platform locale
AppLocalizations _lookupLocalizations() {
  final locale = PlatformDispatcher.instance.locale;
  final isSupported = AppLocalizations.supportedLocales.any((supported) => supported.languageCode == locale.languageCode);
  return lookupAppLocalizations(isSupported ? Locale(locale.languageCode) : const Locale('en'));
}

/// Runs [action] with a database in a background isolate (started by an alarm or by a notification action).
/// The database is shared with the app if it is running.
Future<void> _runInBackground(Future<void> Function(AppDatabase db) action) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await action(db);
  } finally {
    await db.close();
  }
}

/// Updates the notification when a timeblock starts or ends while the app is not running
@pragma('vm:entry-point')
Future<void> _onAlarm() => _runInBackground((db) async {
  // The app normally does this when it starts, so a recording that is still running shows its time of today
  await db.recordingDao.splitOpenRecordingsSpanningMidnight();
  await _refresh(db);
});

/// Starts or stops the recording when the button of the notification is pressed (also while the app is not running).
/// Remembers when the user dismissed the notification, so it is not shown again with the same content.
@pragma('vm:entry-point')
Future<void> _onNotificationResponse(NotificationResponse response) async {
  if (response.notificationResponseType == NotificationResponseType.notificationDismissed) {
    await _runInBackground((db) async {
      final now = DateTime.now();
      final state = await loadFloatingNotificationState(db, now);
      if (state != null) {
        await SharedPreferencesAsync().setString(_dismissedKey, _stateKey(state, now));
      }
    });
  } else if (response.actionId == _toggleRecordingActionId) {
    await _runInBackground((db) async {
      final state = await loadFloatingNotificationState(db, DateTime.now());
      await state?.toggleRecording(db.recordingDao);
      await _refresh(db);
    });
  }
}
