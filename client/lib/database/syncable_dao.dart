import 'package:clock/clock.dart';
import 'package:drift/drift.dart';
import 'package:time_squirrel_client/database/tables.dart';
import 'package:time_squirrel_client/methods.dart';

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

  /// Inserts the new entry [entry] with the syncIdHash of its content (see [calculateSyncIdHash]) and returns its id.
  /// If the same entry already exists, it is not inserted again and the id of the existing entry is returned.
  /// If the entry with that syncIdHash was changed since it was created (e.g. a renamed project), it is another entry now,
  /// so [entry] gets a syncIdHash that is derived from it.
  /// [isTeam] is stored, but is not part of the content.
  Future<int> insertNewEntry(UpdateCompanion<T> entry, {bool? isTeam}) {
    final table = getTableInfo();
    final values = entry.toColumns(false);
    final id = table.asDslTable.id;
    const metadata = {'id', 'last_change', 'sync_id_hash', 'user_id', 'needs_upload'};
    final hasSameContent = Expression.and([
      for (final MapEntry(key: name, :value) in values.entries)
        if (!metadata.contains(name)) table.columnsByName[name]!.isExp(value),
    ]);
    final contentHash = calculateSyncIdHash(entry);

    return transaction(() async {
      var syncIdHash = contentHash;
      for (var number = 2; ; number++) {
        final existing = await (selectOnly(table)
              ..addColumns([id, hasSameContent])
              ..where(table.asDslTable.syncIdHash.equals(syncIdHash)))
            .getSingleOrNull();
        if (existing == null) {
          return into(table).insert(RawValuesInsertable({
            ...values,
            'sync_id_hash': Variable(syncIdHash),
            if (isTeam != null) 'is_team': Variable(isTeam),
          }));
        }
        if (existing.read(hasSameContent) ?? false) return existing.read(id)!;
        syncIdHash = deriveSyncIdHash(contentHash, '$number');
      }
    });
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
    // In a transaction, so another browser tab that syncs at the same time can not insert the entry in between
    await transaction(() async {
      final existing = await getEntryBySyncIdHash(getSyncIdHash(entry));
      if (existing == null) {
        await into(getTableInfo()).insert(getCompanion(entry));
      } else if (overwrite || getLastChange(existing).isBefore(getLastChange(entry))) {
        await (update(getTableInfo())..where((SyncableTable tbl) =>
            tbl.syncIdHash.equals(getSyncIdHash(entry)))).write(getCompanion(entry));
      }
    });
  }

  /// Whether the entries of [projectHashId] are team entries (see [SyncableTable.isTeam])
  Future<bool> isTeamProject(String projectHashId) async =>
      (await db.projectDao.getProjectBySyncIdHash(projectHashId))?.isTeam ?? false;
}