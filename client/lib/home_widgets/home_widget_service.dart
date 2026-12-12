import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';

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

const _widgets = [_recordingWidget, _tasksWidget];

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
  if (uri == null) return;
  await runInBackground((db) async {
    if (await handleHomeWidgetAction(db, uri)) {
      await updateHomeWidgets(db);
      await refreshFloatingNotification(db);
    }
  });
}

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

/// A project the user opened the app with by tapping a widget. It is selected in the recording controls of the home
/// screen. [serial] makes every tap a new value, also for the same project.
typedef HomeWidgetProjectRequest = ({String projectHashId, int serial});

class HomeWidgetProjectRequestNotifier extends Notifier<HomeWidgetProjectRequest?> {
  var _serial = 0;

  @override
  HomeWidgetProjectRequest? build() => null;

  void request(String projectHashId) => state = (projectHashId: projectHashId, serial: ++_serial);
}

final homeWidgetProjectRequestProvider =
    NotifierProvider<HomeWidgetProjectRequestNotifier, HomeWidgetProjectRequest?>(HomeWidgetProjectRequestNotifier.new);

/// Taps on the widgets that open the app (see [homeWidgetOpenHost]), also the one that started the app.
final homeWidgetLaunchProvider = StreamProvider<Uri>((ref) async* {
  if (!usesHomeWidgets) return;
  final controller = StreamController<Uri>();
  void handle(Uri? uri) {
    if (uri != null && uri.scheme == homeWidgetScheme && uri.host == homeWidgetOpenHost) {
      controller.add(uri);
    }
  }

  void logError(Object error) => debugPrint('Could not read the home screen widget launch: $error');
  final subscription = HomeWidget.widgetClicked.listen(handle, onError: logError);
  ref.onDispose(() {
    subscription.cancel();
    controller.close();
  });
  HomeWidget.initiallyLaunchedFromHomeWidget().then(handle).catchError(logError);
  yield* controller.stream;
});
