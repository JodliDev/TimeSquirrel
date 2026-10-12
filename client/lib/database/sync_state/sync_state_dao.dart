import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'sync_state_dao.g.dart';

@DriftAccessor(tables: [SyncStates])
class SyncStateDao extends DatabaseAccessor<AppDatabase> with _$SyncStateDaoMixin {
  SyncStateDao(super.attachedDatabase);

  Stream<List<SyncState>> watchAllSyncStates() {
    return select(syncStates).watch();
  }

  Future<List<SyncState>> getAllSyncStates() {
    return select(syncStates).get();
  }

  Future<List<SyncState>> getEnabledSyncStates() {
    return (select(syncStates)..where((tbl) => tbl.enabled.equals(true))).get();
  }

  Future<SyncState?> getPrimarySyncState() async {
    final list = await getAllSyncStates();
    if (list.isEmpty) return null;
    return list.first;
  }

  Stream<SyncState?> watchPrimarySyncState() {
    return (select(syncStates)..limit(1)).watchSingleOrNull();
  }

  Future<int> insertSyncState(SyncStatesCompanion entry) {
    return into(syncStates).insert(entry);
  }

  Future<void> insertOrUpdateSyncState(SyncStatesCompanion entry) {
    return into(syncStates).insertOnConflictUpdate(entry);
  }

  Future<int> updateLastSync(String url, DateTime lastSync) {
    return (update(syncStates)..where((tbl) => tbl.url.equals(url))).write(
      SyncStatesCompanion(
        lastSync: Value(lastSync),
      ),
    );
  }

  Future<int> deleteSyncState(String url) {
    return (delete(syncStates)..where((tbl) => tbl.url.equals(url))).go();
  }

  Future<int> deleteAllSyncStates() {
    return delete(syncStates).go();
  }

  Future<void> savePrimarySyncState({
    required String url,
    required bool enabled,
    DateTime? lastSync,
  }) async {
    final normalizedUrl = url.trim();
    final existing = await getAllSyncStates();
    await transaction(() async {
      for (final state in existing) {
        if (state.url != normalizedUrl) {
          await deleteSyncState(state.url);
        }
      }
      await insertOrUpdateSyncState(
        SyncStatesCompanion(
          url: Value(normalizedUrl),
          enabled: Value(enabled),
          lastSync: Value(lastSync),
        ),
      );
    });
  }
}
