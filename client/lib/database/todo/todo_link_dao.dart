import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'todo_link_dao.g.dart';

/// Shared logic for junction tables connecting [ToDo] entries to entries of an owner table (e.g. recordings).
mixin ToDoLinkDao<T extends DataClass> on SyncableDao<T> {
  /// Column referencing the owner entry
  GeneratedColumn<int> get ownerIdColumn;
  GeneratedColumn<int> get toDoIdColumn;
  /// Json key of [ownerIdColumn]
  String get ownerIdKey;
  SyncableDao get ownerDao;

  Future<int> insertLink(int ownerId, int toDoId);

  @override
  Map<String, SyncableDao> get syncReferences => {ownerIdKey: ownerDao, 'toDoId': db.toDoDao};

  Stream<List<ToDo>> watchToDosForOwner(int ownerId) {
    final toDos = db.toDos;
    final query = select(toDos).join([
      innerJoin(getTableInfo(), toDoIdColumn.equalsExp(toDos.id)),
    ])
      ..where(ownerIdColumn.equals(ownerId))
      ..orderBy([OrderingTerm.asc(toDos.id)]);
    return query.map((row) => row.readTable(toDos)).watch();
  }

  /// Creates a new [ToDo] and connects it to the owner entry with [ownerId]
  Future<int> addToDoForOwner(int ownerId, {required String title, String description = ''}) {
    return transaction(() async {
      final toDoId = await db.toDoDao.addToDo(title: title, description: description);
      await insertLink(ownerId, toDoId);
      return toDoId;
    });
  }

  Future<void> saveLinkDeletionsForOwner(int ownerId) => _saveLinkDeletionsFor(ownerIdColumn, ownerId);

  Future<void> saveLinkDeletionsForToDo(int toDoId) => _saveLinkDeletionsFor(toDoIdColumn, toDoId);

  /// Deletes links one by one, so the deletions are recorded for syncing
  Future<void> _saveLinkDeletionsFor(GeneratedColumn<int> column, int value) async {
    final table = getTableInfo();
    final idColumn = table.asDslTable.id;
    final ids = await (selectOnly(table)
      ..addColumns([idColumn])
      ..where(column.equals(value))
    ).map((row) => row.read(idColumn)!).get();

    for (final id in ids) {
      await createDeletionEntry(id);
    }
  }

  @override
  Future<Map<String, dynamic>> mapToJson(T entry) async {
    final json = entry.toJson();
    await idsToSyncIdHashes(json);
    return json;
  }
}

@DriftAccessor(tables: [RecordingToDos, Recordings, ToDos])
class RecordingToDoDao extends DatabaseAccessor<AppDatabase> with _$RecordingToDoDaoMixin, SyncableDao<RecordingToDo>, ToDoLinkDao<RecordingToDo> {
  RecordingToDoDao(super.attachedDatabase);

  @override
  GeneratedColumn<int> get ownerIdColumn => recordingToDos.recordingId;

  @override
  GeneratedColumn<int> get toDoIdColumn => recordingToDos.toDoId;

  @override
  String get ownerIdKey => 'recordingId';

  @override
  SyncableDao get ownerDao => db.recordingDao;

  @override
  Future<int> insertLink(int ownerId, int toDoId) async {
    final recordingSyncHashId = await db.recordingDao.getSyncIdHashById(ownerId);
    final todoSyncHashId = await db.toDoDao.getSyncIdHashById(toDoId);
    if(recordingSyncHashId == null || todoSyncHashId == null) {
      return 0;
    }

    return into(recordingToDos).insert(RecordingToDosCompanion.insert(
        recordingId: ownerId,
        toDoId: toDoId,
        syncIdHash: Value(calculateSyncIdHashFromString(recordingSyncHashId + todoSyncHashId)
    )));
  }

  @override
  Future<RecordingToDo> getFromJson(Map<String, dynamic> map) async {
    await syncIdHashesToIds(map);
    return RecordingToDo.fromJson(map);
  }

  @override
  UpdateCompanion<RecordingToDo> getCompanion(RecordingToDo entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(RecordingToDo entry) => entry.lastChange;

  @override
  String getSyncIdHash(RecordingToDo entry) => entry.syncIdHash;

  @override
  TableInfo<SyncableTable, RecordingToDo> getTableInfo() => recordingToDos;

  @override
  String get syncTableName => 'recording_todo';
}

@DriftAccessor(tables: [TimeblockToDos, Timeblocks, ToDos])
class TimeblockToDoDao extends DatabaseAccessor<AppDatabase> with _$TimeblockToDoDaoMixin, SyncableDao<TimeblockToDo>, ToDoLinkDao<TimeblockToDo> {
  TimeblockToDoDao(super.attachedDatabase);

  @override
  GeneratedColumn<int> get ownerIdColumn => timeblockToDos.timeblockId;

  @override
  GeneratedColumn<int> get toDoIdColumn => timeblockToDos.toDoId;

  @override
  String get ownerIdKey => 'timeblockId';

  @override
  SyncableDao get ownerDao => db.timeblockDao;

  @override
  Future<int> insertLink(int ownerId, int toDoId) async {
    final timeblockSyncHashId = await db.timeblockDao.getSyncIdHashById(ownerId);
    final todoSyncHashId = await db.toDoDao.getSyncIdHashById(toDoId);
    if(timeblockSyncHashId == null || todoSyncHashId == null) {
      return 0;
    }

    return into(timeblockToDos).insert(TimeblockToDosCompanion.insert(
        timeblockId: ownerId,
        toDoId: toDoId,
        syncIdHash: Value(calculateSyncIdHashFromString(timeblockSyncHashId + todoSyncHashId)
        )));
  }

  @override
  Future<TimeblockToDo> getFromJson(Map<String, dynamic> map) async {
    await syncIdHashesToIds(map);
    return TimeblockToDo.fromJson(map);
  }

  @override
  UpdateCompanion<TimeblockToDo> getCompanion(TimeblockToDo entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(TimeblockToDo entry) => entry.lastChange;

  @override
  String getSyncIdHash(TimeblockToDo entry) => entry.syncIdHash;

  @override
  TableInfo<SyncableTable, TimeblockToDo> getTableInfo() => timeblockToDos;

  @override
  String get syncTableName => 'timeblock_todo';
}
