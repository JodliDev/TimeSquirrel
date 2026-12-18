import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../services/sync_event_listener.dart';
import '../services/sync_service.dart';
import 'pro_provider.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(AppDatabase.provider);
  // Started by [startSyncServiceProvider], so syncing does not delay the first frame
  final service = SyncService(
    db: db,
    autoInit: false,
    purchaseService: ref.watch(purchaseServiceProvider),
    onPurchaseIdsChanged: () => ref.invalidate(proBoughtStatusProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Starts the [syncServiceProvider] (again whenever it is recreated). Watched by the root widget after the first frame.
final startSyncServiceProvider = Provider<void>((ref) {
  ref.watch(syncServiceProvider).start();
  ref.watch(syncEventListenerProvider);
});

/// Syncs whenever the server reports changes of other devices or team members (see [SyncEventListener]).
/// Only connected while the app is in the foreground. Returning to the foreground connects again, which also syncs.
final syncEventListenerProvider = Provider<SyncEventListener>((ref) {
  final listener = SyncEventListener(ref.watch(syncServiceProvider));
  final lifecycle = AppLifecycleListener(
    onResume: listener.resume,
    onPause: listener.pause,
    onDetach: listener.pause,
  );
  ref.onDispose(() {
    lifecycle.dispose();
    listener.dispose();
  });
  listener.resume();
  return listener;
});

/// The current [SyncState], updated whenever the settings change
final syncStateProvider = StreamProvider<SyncState?>((ref) {
  final db = ref.watch(AppDatabase.provider);
  final query = db.select(db.settings)
    ..where((tbl) => tbl.key.isIn(SyncStates.settingsKeys.map((k) => k.value)));
  return query.watch().asyncMap((_) => db.syncStates.getSyncState()).distinct();
});

/// The current [TeamState], updated whenever the settings change
final teamStateProvider = StreamProvider<TeamState>((ref) {
  final db = ref.watch(AppDatabase.provider);
  final query = db.select(db.settings)
    ..where((tbl) => tbl.key.isIn(TeamStates.settingsKeys.map((k) => k.value)));
  return query.watch().asyncMap((_) => db.teamStates.getTeamState()).distinct();
});

/// The progress of the current or last sync with the server
final syncStatusProvider = StreamProvider<SyncStatus?>((ref) async* {
  final service = ref.watch(syncServiceProvider);
  yield service.status;
  yield* service.statusStream;
});

/// Open tasks that were assigned to the user by another device or team member (see [SyncService.assignedTasksStream])
final assignedTasksProvider = StreamProvider<List<Task>>((ref) => ref.watch(syncServiceProvider).assignedTasksStream);
