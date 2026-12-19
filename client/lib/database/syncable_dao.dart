import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/tables.dart';

import 'database.dart';

mixin SyncableDao<T extends DataClass> on DatabaseAccessor<AppDatabase> {
  TableInfo<SyncableTable, T> getTableInfo();
  String getSyncIdHash(T entry);
  DateTime getLastChange(T entry);
  UpdateCompanion<T> getCompanion(T entry);
  Future<T> getFromJson(Map<String, dynamic> map);
  Future<Map<String, dynamic>> mapToJson(T entry);

  /// [entry] as payload for the server (in the format of the updates of a sync request)
  Future<Map<String, dynamic>> toServerJson(T entry) async => (await mapToJson(entry))..remove('needsUpload');

  /// Saves the payload [json] of the server (see [upsertEntry]). Throws if [json] is malformed
  Future<T> upsertServerJson(Map<String, dynamic> json, {bool overwrite = false}) async {
    // Entries of the server do not have to be uploaded again
    final entry = await getFromJson({...json, 'needsUpload': false});
    await upsertEntry(entry, overwrite: overwrite);
    return entry;
  }

  /// Entries that were changed on this device and not accepted by the server yet (see [SyncableTable.needsUpload])
  Future<List<T>> getEntriesToUpload() {
    return (select(getTableInfo())..where((tbl) => tbl.needsUpload.equals(true))).get();
  }

  /// Marks [sent] as accepted by the server, unless the entry was changed since it was sent
  Future<void> markUploaded(T sent) {
    return transaction(() async {
      // Compared as json, since == of data classes compares lists (e.g. Timeblock.exceptionDates) by identity
      final current = await getEntryBySyncIdHash(getSyncIdHash(sent));
      if (current == null || current.toJsonString() != sent.toJsonString()) return;
      await (update(getTableInfo())..where((tbl) => tbl.syncIdHash.equals(getSyncIdHash(sent)))).write(RawValuesInsertable({
        'needs_upload': const Constant(false),
        // Otherwise the update trigger changes lastChange
        'last_change': Variable(getLastChange(sent)),
      }));
    });
  }

  Future<T?> getEntryBySyncIdHash(String syncIdHash) {
    return (select(getTableInfo())..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).getSingleOrNull();
  }

  Future<int> deleteEntry(int id) async {
    final entry = await (select(getTableInfo())..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
    final count = await (delete(getTableInfo())..where((tbl) => tbl.id.equals(id))).go();
    if (entry != null) {
      final syncIdHash = getSyncIdHash(entry);
      await db.deletionDao.insertDeletion(
        table: getTableInfo().actualTableName,
        syncIdHash: syncIdHash,
        deleteDate: clock.now(),
      );
    }
    return count;
  }

  /// Deletes the entry without creating a [Deletion]. If [onlyTeam] is true, entries that are not team entries are kept.
  Future<int> silentlyDeleteEntryBySyncIdHash(String syncIdHash, {bool onlyTeam = false}) async {
    return await (delete(getTableInfo())
          ..where((tbl) => tbl.syncIdHash.equals(syncIdHash))
          ..where((tbl) => onlyTeam ? tbl.isTeam.equals(true) : const Constant(true)))
        .go();
  }

  /// Deletes the team entries of other members than [ownUserId] without creating [Deletion]s
  /// (e.g. after the permission to read them was removed)
  Future<int> silentlyDeleteTeamEntriesOfOthers(int? ownUserId) {
    return (delete(getTableInfo())
          ..where((tbl) => tbl.isTeam.equals(true) & tbl.userId.isNotNull())
          ..where((tbl) => ownUserId == null ? const Constant(true) : tbl.userId.equals(ownUserId).not()))
        .go();
  }

  /// Inserts [entry] or updates the existing entry if [entry] is newer. If [overwrite] is true, the existing entry is
  /// always replaced (e.g. to restore an entry that the user is not allowed to change).
  Future<void> upsertEntry(T entry, {bool overwrite = false}) async {
    if (getSyncIdHash(entry).isEmpty) return;
    final existing = await getEntryBySyncIdHash(getSyncIdHash(entry));
    if (existing == null) {
      await into(getTableInfo()).insert(getCompanion(entry));
    } else if (overwrite || getLastChange(existing).isBefore(getLastChange(entry))) {
      await (update(getTableInfo())..where((SyncableTable tbl) =>
          tbl.syncIdHash.equals(getSyncIdHash(entry)))).write(getCompanion(entry));
    }
  }

  /// Whether the entries of [projectHashId] are team entries (see [SyncableTable.isTeam])
  Future<bool> isTeamProject(String projectHashId) async =>
      (await db.projectDao.getProjectBySyncIdHash(projectHashId))?.isTeam ?? false;
}