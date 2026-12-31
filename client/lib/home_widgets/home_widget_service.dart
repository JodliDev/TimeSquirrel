import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

import '../background_sync/background_sync.dart';
import '../database/database.dart';
import '../floating_notification/floating_notification_provider.dart';
import '../floating_notification/mobile/mobile_notifications.dart';
import '../l10n/platform_localizations.dart';
import '../methods.dart';
import 'home_widget_data.dart';

/// Home screen widgets exist on Android and iOS
bool get usesHomeWidgets =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// Shared between the app and the widget extension on iOS (also set in both `.entitlements` files)
const homeWidgetAppGroupId = 'group.at.jodlidev.timesquirrel.client';

/// The play button with the project, description and payment (like the recording controls of the home screen)
const _recordingWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.RecordingWidgetProvider',
  ios: 'RecordingWidget',
);

/// The tasks of the project (like the task list below the recording controls of the home screen)
const _tasksWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.TasksWidgetProvider',
  ios: 'TasksWidget',
);

/// The upcoming timeblocks, grouped by day
const _agendaWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.AgendaWidgetProvider',
  ios: 'AgendaWidget',
);

/// The timeblocks of the current calendar week
const _weekWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.WeekWidgetProvider',
  ios: 'WeekWidget',
);

/// The days of the current month with a bar for each timeblock
const _monthWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.MonthWidgetProvider',
  ios: 'MonthWidget',
);

/// A timeline of today, and of tomorrow if the widget is wide enough
const _dayWidget = (
  android: 'at.jodlidev.timesquirrel.client.widgets.DayWidgetProvider',
  ios: 'DayWidget',
);

const _widgets = [_recordingWidget, _tasksWidget, _agendaWidget, _dayWidget, _weekWidget, _monthWidget];

Future<void> _pendingUpdate = Future.value();

/// Writes a new snapshot of [db] for the widgets and redraws them. Runs after all previously started updates.
/// Errors are logged, as the widgets are not essential for the app.
Future<void> updateHomeWidgets(AppDatabase db) {
  return _pendingUpdate = _pendingUpdate.then((_) async {
    try {
      final now = clock.now();
      final snapshot = await buildHomeWidgetSnapshot(db, lookupPlatformLocalizations(), now);
      if (HomeWidget.groupId == null) {
        await HomeWidget.setAppGroupId(homeWidgetAppGroupId);
      }
      await HomeWidget.saveWidgetData<String>(homeWidgetSnapshotKey, jsonEncode(snapshot));
      final updateTimes = homeWidgetUpdateTimes(snapshot, now);
      for (final widget in _widgets) {
        await HomeWidget.updateWidget(qualifiedAndroidName: widget.android, iOSName: widget.ios);
        // iOS widgets plan their own timeline from the snapshot
        if (defaultTargetPlatform == TargetPlatform.android) {
          await HomeWidget.scheduleWidgetUpdates(updateTimes, qualifiedAndroidName: widget.android);
        }
      }
    } catch (error, stackTrace) {
      debugPrint('Could not update the home screen widgets: $error\n$stackTrace');
    }
  });
}

/// Handles the buttons of the widgets. Runs in a background isolate (also while the app is not running).
@pragma('vm:entry-point')
Future<void> homeWidgetBackgroundCallback(Uri? uri) async {
  final now = clock.now();
  if (uri == null) return;
  await runInBackground((db) async {
    if (await handleHomeWidgetAction(db, uri, now, () => syncBeforeAction(db))) {
      await updateHomeWidgets(db);
      await refreshFloatingNotification(db);
      await syncAfterAction(db);
    }
  });
}

/// A tap on a widget that opened the app. Has no ==, so tapping the same place again is a new request.
sealed class HomeWidgetRequest {
  const HomeWidgetRequest();

  /// Null if [uri] is not one of the uris that open the app
  static HomeWidgetRequest? fromUri(Uri? uri) {
    if (uri == null || uri.scheme != homeWidgetScheme) return null;
    switch (uri.host) {
      case homeWidgetAddTaskHost:
        final projectHashId = uri.queryParameters['project'];
        return projectHashId == null ? null : AddTaskRequest(projectHashId);
      case homeWidgetShowTimeHost:
        final time = int.tryParse(uri.queryParameters['time'] ?? '');
        return time == null ? null : ShowTimeRequest(DateTime.fromMillisecondsSinceEpoch(time));
    }
    return null;
  }
}

/// The add button of the tasks widget on iOS (see [homeWidgetAddTaskHost])
class AddTaskRequest extends HomeWidgetRequest {
  final String projectHashId;

  AddTaskRequest(this.projectHashId);
}

/// A timeblock of a widget (see [homeWidgetShowTimeHost])
class ShowTimeRequest extends HomeWidgetRequest {
  final DateTime time;

  ShowTimeRequest(this.time);
}

/// Emits when a widget opened the app, also if that started the app. Handled by the root widget.
final homeWidgetRequestProvider = StreamProvider<HomeWidgetRequest>((ref) async* {
  if (!usesHomeWidgets) return;
  final launch = HomeWidgetRequest.fromUri(await HomeWidget.initiallyLaunchedFromHomeWidget());
  if (launch != null) yield launch;
  yield* HomeWidget.widgetClicked
      .map(HomeWidgetRequest.fromUri)
      .where((request) => request != null)
      .cast<HomeWidgetRequest>();
});

/// Keeps the widgets up to date while the app is running. Watched by the root widget.
final homeWidgetSyncProvider = Provider<void>((ref) {
  if (!usesHomeWidgets) return;
  final db = ref.watch(AppDatabase.provider);

  HomeWidget.setAppGroupId(homeWidgetAppGroupId)
      .then((_) => HomeWidget.registerInteractivityCallback(homeWidgetBackgroundCallback))
      .catchError((Object error) {
    debugPrint('Could not set up the home screen widgets: $error');
    return null;
  });

  Timer? debounce;
  void scheduleUpdate() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 300), () => updateHomeWidgets(db));
  }

  // The team permissions are stored in the settings
  final subscription = db
      .tableUpdates(TableUpdateQuery.onAllTables([db.projects, db.timeblocks, db.recordings, db.tasks, db.settings]))
      .listen((_) => scheduleUpdate());
  // A new day brings new timeblocks into the snapshot
  ref.listen(currentMinuteProvider.select((now) => now.asData == null ? null : normalizeDate(now.asData!.value)),
      (_, __) => scheduleUpdate());
  scheduleUpdate();

  ref.onDispose(() {
    debounce?.cancel();
    subscription.cancel();
  });
});
