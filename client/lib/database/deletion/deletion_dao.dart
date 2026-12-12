import 'package:clock/clock.dart';
import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'deletion_dao.g.dart';

@DriftAccessor(tables: [Deletions])
class DeletionDao extends DatabaseAccessor<AppDatabase> with _$DeletionDaoMixin {
  DeletionDao(super.attachedDatabase);

  /// All deletions that were not sent to the server yet, oldest first
  Future<List<Deletion>> getAllDeletions() {
    return (select(deletions)..orderBy([(tbl) => OrderingTerm(expression: tbl.id)])).get();
  }

  Future<int> insertDeletion({
    required String table,
    required String syncIdHash,
    DateTime? deleteDate,
  }) {
    return into(deletions).insert(
      DeletionsCompanion.insert(
        table: table,
        syncIdHash: syncIdHash,
        deleteDate: deleteDate ?? clock.now(),
      ),
    );
  }

  Future<int> deleteDeletionsByIds(List<int> ids) {
    if (ids.isEmpty) return Future.value(0);
    return (delete(deletions)..where((tbl) => tbl.id.isIn(ids))).go();
  }

  Future<int> deleteDeletionsBySyncIdHash(String syncIdHash) {
    return (delete(deletions)..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).go();
  }

  Future<int> deleteAllDeletions() {
    return delete(deletions).go();
  }
}
