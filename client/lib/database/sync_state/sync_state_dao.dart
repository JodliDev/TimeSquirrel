import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'sync_state_dao.g.dart';

@DriftAccessor(tables: [SyncStates])
class SyncStateDao extends DatabaseAccessor<AppDatabase> with _$SyncStateDaoMixin {
  SyncStateDao(super.attachedDatabase);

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

  Future<int> clearCredentials(String url) {
    return (update(syncStates)..where((tbl) => tbl.url.equals(url))).write(
      const SyncStatesCompanion(
        userId: Value(null),
        token: Value(null),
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
    int? userId,
    String? token,
  }) async {
    final normalizedUrl = url.trim();
    final existing = await getAllSyncStates();
    await transaction(() async {
      SyncState? currentForUrl;
      for (final state in existing) {
        if (state.url != normalizedUrl) {
          await deleteSyncState(state.url);
        } else {
          currentForUrl = state;
        }
      }
      await insertOrUpdateSyncState(
        SyncStatesCompanion(
          url: Value(normalizedUrl),
          enabled: Value(enabled),
          lastSync: Value(lastSync ?? currentForUrl?.lastSync),
          userId: userId != null ? Value(userId) : Value(currentForUrl?.userId),
          token: token != null ? Value(token) : Value(currentForUrl?.token),
        ),
      );
    });
  }
}
