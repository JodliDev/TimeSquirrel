import 'package:drift/drift.dart' show TableUpdateQuery;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';
import '../services/sync_service.dart';

final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(AppDatabase.provider);
  final service = SyncService(db: db);
  ref.onDispose(service.dispose);
  return service;
});

/// The current [SyncState], updated whenever the settings change
final syncStateProvider = StreamProvider<SyncState?>((ref) async* {
  final db = ref.watch(AppDatabase.provider);
  yield await db.syncStates.getSyncState();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onTable(db.settings))) {
    yield await db.syncStates.getSyncState();
  }
});

/// The progress of the current or last sync with the server
final syncStatusProvider = StreamProvider<SyncStatus?>((ref) async* {
  final service = ref.watch(syncServiceProvider);
  yield service.status;
  yield* service.statusStream;
});
