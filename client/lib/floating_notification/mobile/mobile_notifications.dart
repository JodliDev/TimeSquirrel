import 'package:clock/clock.dart';
import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:time_squirrel_client/floating_notification/mobile/android_floating_notification.dart';
import 'package:time_squirrel_client/floating_notification/mobile/ios_floating_notification.dart';

import '../../background_sync/background_sync.dart';
import '../../background_sync/recording_action.dart';
import '../../database/database.dart';
import '../../home_widgets/home_widget_service.dart';
import '../../providers/hide_floating_notification_provider.dart';
import '../../providers/timeblocks_provider.dart';
import '../../task_reminders/task_reminders.dart';
import '../floating_notification_provider.dart';

/// Code shared by the floating notification on mobile platforms (Android and iOS),
/// where it is a system notification that also has to be updated while the app is not running.

final notificationsPlugin = FlutterLocalNotificationsPlugin();

bool _isInitialized = false;

/// Asks for the permissions the floating notification needs on the current platform (if it needs any)
Future<void> requestFloatingNotificationPermission() async {
  if (usesAndroidFloatingNotification) {
    await requestAndroidNotificationPermission();
  } else if (usesIosFloatingNotification) {
    await requestIosNotificationPermission();
  }
}

/// Updates the floating notification after the database was changed outside of the app (e.g. by a home screen widget)
Future<void> refreshFloatingNotification(AppDatabase db) async {
  if (usesAndroidFloatingNotification) {
    await refreshAndroidFloatingNotification(db);
  } else if (usesIosFloatingNotification) {
    await refreshIosFloatingNotification(db);
  }
}

/// Shows the floating notification on platforms where it is not part of the widget tree
/// (on desktop platforms it is a window, see `desktop/desktop_windows.dart`). Called by the root widget.
void watchFloatingNotification(WidgetRef ref) {
  if (usesAndroidFloatingNotification) {
    ref.watch(androidFloatingNotificationProvider);
  } else if (usesIosFloatingNotification) {
    ref.watch(iosFloatingNotificationProvider);
  }
}

/// Initializes [notificationsPlugin] once per isolate (also in background isolates).
/// [onBackgroundResponse] handles the buttons of the notification, it is called in a background isolate.
Future<void> initializeNotifications(
  InitializationSettings settings,
  DidReceiveBackgroundNotificationResponseCallback onBackgroundResponse,
) async {
  if (_isInitialized) {
    return;
  }
  await notificationsPlugin.initialize(settings: settings, onDidReceiveBackgroundNotificationResponse: onBackgroundResponse);
  _isInitialized = true;
}

/// Keeps the floating notification of a mobile platform in sync while the app is running:
/// [refresh] is called whenever [floatingNotificationStateProvider], the timeblocks or the task reminders change
/// ([refresh] also schedules the reminders of tasks and timeblocks, see reminder.dart).
/// [requestPermission] is called the first time the floating notification should be shown.
Provider<void> createFloatingNotificationSyncProvider({
  required Future<void> Function(AppDatabase, FloatingNotificationState?) refresh,
  required Future<void> Function() requestPermission,
}) {
  var requestedPermission = false;
  return Provider<void>((ref) {
    final db = ref.watch(AppDatabase.provider);
    ref.listen(floatingNotificationStateProvider, (_, state) {
      // A recording also shows the notification, so the permission is not only requested for reminders.
      // iOS discards notifications that are scheduled before the permission was granted.
      if (state != null && !requestedPermission) {
        requestedPermission = true;
        requestPermission().then((_) => refresh(db, state));
      } else {
        refresh(db, state);
      }
    }, fireImmediately: true);
    Future<void> refreshUpcoming() async {
      final state = await getActiveNotification(now: clock.now(), db: db);
      await refresh(db, state);
    }
    // Upcoming changes depend on all timeblocks (not only on the current state)
    ref.listen(allTimeblocksProvider, (_, __) => refreshUpcoming());
    ref.listen(reminderTasksProvider, (_, __) => refreshUpcoming());
    // Notifications of upcoming timeblocks might be scheduled already
    ref.listen(hideFloatingNotificationProvider, (_, __) => refreshUpcoming());
  });
}

Future<void> _pendingTask = Future.value();

/// Runs [task] after all previously started tasks have finished (so an older state never replaces a newer one).
/// Errors are logged, as the notification is not essential for the app.
Future<void> runSerialized(String description, Future<void> Function() task) {
  return _pendingTask = _pendingTask.then((_) async {
    try {
      await task();
    } catch (error, stackTrace) {
      debugPrint('Could not $description: $error\n$stackTrace');
    }
  });
}

String floatingNotificationKey(FloatingNotificationState state) {
  final date = state.getStartDate();
  return [date.millisecondsSinceEpoch, state.project.syncIdHash, state.recording?.id ?? '', state.timeblock?.id ?? ''].join('|');
}
({ int timestamp, String projectHashId, int? recordingId, int? timeblockId })? decipherFloatingNotificationKey(String payload) {
  final parts = payload.split('|');

  if (parts.length != 4) {
    return null;
  }
  return (
    timestamp: int.tryParse(parts[0]) ?? 0,
    projectHashId: parts[1],
    recordingId: int.tryParse(parts[2]),
    timeblockId: int.tryParse(parts[3]),
  );
}

/// Runs [action] with a database in a background isolate (started by the system, e.g. by a notification button).
/// The database is shared with the app if it is running.
Future<void> runInBackground(Future<void> Function(AppDatabase db) action) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  final db = AppDatabase();
  try {
    await action(db);
  } finally {
    await db.close();
  }
}

/// Marks the task of the reminder notification with [payload] as done (the "Mark as done" button, also while the app
/// is not running), then updates the notifications with [refresh]
Future<void> onTaskReminderResponse(String? payload, Future<void> Function(AppDatabase, FloatingNotificationState?) refresh) async {
  if (!isTaskReminderKey(payload)) {
    return;
  }
  await runInBackground((db) async {
    await markTaskDoneFromReminder(db, payload!);
    await refresh(db, await getActiveNotification(now: clock.now(), db: db));
    if (usesHomeWidgets) {
      await updateHomeWidgets(db);
    }
  });
}

/// A positive notification id derived from [key] with the 32 bit FNV-1a hash
/// (String.hashCode is not guaranteed to stay the same between app starts)
int notificationIdOf(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return (hash & 0x3fffffff) + 1;
}

/// Handles the button of the floating notification with [payload], also while the app is not running. Then updates the
/// notifications with [refresh] and sends the change to the other devices.
Future<void> onNotificationResponse(String? payload, Future<void> Function(AppDatabase, FloatingNotificationState?) refresh) async {
  final now = clock.now();
  if (decipherFloatingNotificationKey(payload ?? '') == null) {
    return;
  }

  await runInBackground((db) async {
    await handleFloatingNotificationButton(db, payload!, now, () => syncBeforeAction(db));
    await refresh(db, await getActiveNotification(now: clock.now(), db: db));
    if (usesHomeWidgets) {
      await updateHomeWidgets(db);
    }
    await syncAfterAction(db);
  });
}

/// Starts or stops the recording that the floating notification with [payload] offered when its button was tapped at
/// [now] (see [runRecordingAction])
@visibleForTesting
Future<void> handleFloatingNotificationButton(AppDatabase db, String payload, DateTime now, [Future<void> Function()? sync]) async {
  final ids = decipherFloatingNotificationKey(payload);
  if (ids == null) return;

  await runRecordingAction(
    db,
    // Notifications of a running recording offer to stop it, all others to start one
    ids.recordingId == null ? RecordingAction.start : RecordingAction.stop,
    recordingId: ids.recordingId,
    now: now,
    sync: sync,
    start: () async {
      // Notifications can not show a dialog, so team projects without the permission are ignored
      final project = await db.projectDao.getProjectBySyncIdHash(ids.projectHashId);
      if (project == null ||
          !await db.projectDao.canCreateIn(ids.projectHashId, recordingsTable)) {
        return;
      }
      final timeblock = ids.timeblockId == null ? null : await db.timeblockDao.getTimeblock(ids.timeblockId!);
      await db.recordingDao.startRecording(
        projectHashId: ids.projectHashId,
        description: timeblock?.description,
        paymentType: project.defaultPaymentType,
        payment: project.defaultPayment,
        now: now,
      );
    },
  );
}
