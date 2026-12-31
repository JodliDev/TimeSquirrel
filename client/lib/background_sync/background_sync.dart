import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../floating_notification/mobile/mobile_notifications.dart';
import '../home_widgets/home_widget_service.dart';
import '../providers/sync_service_provider.dart';
import '../services/sync_service.dart';

/// Syncs about every 6 hours while the app is not running, so the home screen widgets and notifications also show changes
/// of other devices. Android and iOS decide when exactly it runs:
/// - Android: WorkManager, see `BackgroundSyncWorker.kt`
/// - iOS: BGTaskScheduler, see `BackgroundSync.swift`. Runs less often if the app is rarely used, and not at all after the
///   user closed the app in the app switcher (until it is opened again)
///
/// The platform code starts [runBackgroundSyncApp] in its own Flutter engine, which is kept alive for the same reason as
/// the one of `AddTaskActivity.kt`: the database isolate that is shared with the app may belong to it.
bool get usesBackgroundSync =>
    !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

/// The app sends `schedule` and `cancel`. In the engine of the background sync, the Dart code answers with `ready` once and
/// the platform code sends `sync` for every sync. Keep the names in sync with the platform code.
const _channel = MethodChannel('at.jodlidev.timesquirrel/background_sync');

/// Schedules the background sync while syncing is set up and enabled. Watched by the root widget.
final backgroundSyncScheduleProvider = Provider<void>((ref) {
  if (!usesBackgroundSync) return;
  // Null while the state is loading
  final isEnabled = syncStateProvider.select((state) => state.hasValue ? state.value?.enabled ?? false : null);
  ref.listen(isEnabled, (_, enabled) async {
    if (enabled == null) return;
    try {
      await _channel.invokeMethod<void>(enabled ? 'schedule' : 'cancel');
    } catch (error) {
      debugPrint('Could not schedule the background sync: $error');
    }
  }, fireImmediately: true);
});

/// Waits for the platform code to start a sync. Used by `backgroundSyncMain` in main.dart
void runBackgroundSyncApp() {
  WidgetsFlutterBinding.ensureInitialized();
  Future<bool>? currentSync;
  _channel.setMethodCallHandler((call) async {
    if (call.method != 'sync') throw MissingPluginException();
    // iOS may stop waiting for a sync and start the next one before the first one is finished
    return currentSync ??= _syncInBackground().whenComplete(() => currentSync = null);
  });
  _channel.invokeMethod<void>('ready');
}

Future<bool> _syncInBackground() async {
  var success = false;
  try {
    await runInBackground((db) async {
      final service = SyncService(db: db, autoInit: false);
      try {
        success = await backgroundSync(db, service);
      } finally {
        service.dispose();
      }
    });
  } catch (error, stackTrace) {
    debugPrint('Background sync failed: $error\n$stackTrace');
  }
  return success;
}

Future<void> _withActionSyncService(AppDatabase db, Future<void> Function(SyncService service) action) async {
  final service = SyncService(db: db, autoInit: false);
  try {
    await action(service);
  } finally {
    service.dispose();
  }
}

/// Receives the changes of other devices before a button of a notification or widget is handled. A failed sync is ignored
Future<void> syncBeforeAction(AppDatabase db) => _withActionSyncService(db, (service) => service.sync());

/// Sends the changes of a button of a notification or widget to the other devices (otherwise they would only be sent once
/// the app is opened or with the next background sync)
Future<void> syncAfterAction(AppDatabase db) => _withActionSyncService(db, (service) => backgroundSync(db, service));

/// Syncs with [service], then updates the home screen widgets and notifications. Returns whether the sync succeeded.
/// Does nothing if syncing is not set up (anymore).
Future<bool> backgroundSync(AppDatabase db, SyncService service) async {
  if (!((await db.syncStates.getSyncState())?.enabled ?? false)) return true;
  final result = await service.sync();
  if (!result.success) {
    debugPrint('Background sync failed: ${result.message}');
  }
  // Also after a failed sync: a part of the changes may have been received
  await updateHomeWidgets(db);
  await refreshFloatingNotification(db);
  return result.success;
}
