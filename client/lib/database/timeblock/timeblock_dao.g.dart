// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'timeblock_dao.dart';

// ignore_for_file: type=lint
mixin _$TimeblockDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $TimeblocksTable get timeblocks => attachedDatabase.timeblocks;
  $RecordingsTable get recordings => attachedDatabase.recordings;
  $ToDosTable get toDos => attachedDatabase.toDos;
  $RecordingToDosTable get recordingToDos => attachedDatabase.recordingToDos;
  $TimeblockToDosTable get timeblockToDos => attachedDatabase.timeblockToDos;
  $SyncStatesTable get syncStates => attachedDatabase.syncStates;
  $DeletionsTable get deletions => attachedDatabase.deletions;
  Selectable<Timeblock> selectTimeblocksForDay(DateTime myDate) {
    return customSelect(
        'SELECT * FROM Timeblocks WHERE date = ?1 OR(date <= ?1 AND(end_recurrence IS NULL OR end_recurrence >= ?1)AND(recurrence = \'daily\' OR(recurrence = \'weekly\' AND STRFTIME(\'%w\', datetime(date, \'unixepoch\')) = STRFTIME(\'%w\', datetime(?1, \'unixepoch\')))))ORDER BY start_time - date',
        variables: [
          Variable<DateTime>(myDate)
        ],
        readsFrom: {
          this.timeblocks,
        }).asyncMap(this.timeblocks.mapFromRow);
  }

  TimeblockDaoManager get managers => TimeblockDaoManager(this);
}

class TimeblockDaoManager {
  final _$TimeblockDaoMixin _db;
  TimeblockDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db.attachedDatabase, _db.timeblocks);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db.attachedDatabase, _db.recordings);
  $$ToDosTableTableManager get toDos =>
      $$ToDosTableTableManager(_db.attachedDatabase, _db.toDos);
  $$RecordingToDosTableTableManager get recordingToDos =>
      $$RecordingToDosTableTableManager(
          _db.attachedDatabase, _db.recordingToDos);
  $$TimeblockToDosTableTableManager get timeblockToDos =>
      $$TimeblockToDosTableTableManager(
          _db.attachedDatabase, _db.timeblockToDos);
  $$SyncStatesTableTableManager get syncStates =>
      $$SyncStatesTableTableManager(_db.attachedDatabase, _db.syncStates);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db.attachedDatabase, _db.deletions);
}
