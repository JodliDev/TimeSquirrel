// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'recording_dao.dart';

// ignore_for_file: type=lint
mixin _$RecordingDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $RecordingsTable get recordings => attachedDatabase.recordings;
  $TimeblocksTable get timeblocks => attachedDatabase.timeblocks;
  $ToDosTable get toDos => attachedDatabase.toDos;
  $RecordingToDosTable get recordingToDos => attachedDatabase.recordingToDos;
  $TimeblockToDosTable get timeblockToDos => attachedDatabase.timeblockToDos;
  $SyncStatesTable get syncStates => attachedDatabase.syncStates;
  $DeletionsTable get deletions => attachedDatabase.deletions;
  Selectable<Recording> selectRecordingsForDay(DateTime myDate) {
    return customSelect(
        'SELECT * FROM Recordings WHERE date = ?1 ORDER BY start_time',
        variables: [
          Variable<DateTime>(myDate)
        ],
        readsFrom: {
          this.recordings,
        }).asyncMap(this.recordings.mapFromRow);
  }

  RecordingDaoManager get managers => RecordingDaoManager(this);
}

class RecordingDaoManager {
  final _$RecordingDaoMixin _db;
  RecordingDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db.attachedDatabase, _db.recordings);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db.attachedDatabase, _db.timeblocks);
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
