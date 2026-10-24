// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'todo_link_dao.dart';

// ignore_for_file: type=lint
mixin _$RecordingToDoDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $RecordingsTable get recordings => attachedDatabase.recordings;
  $ToDosTable get toDos => attachedDatabase.toDos;
  $RecordingToDosTable get recordingToDos => attachedDatabase.recordingToDos;
  RecordingToDoDaoManager get managers => RecordingToDoDaoManager(this);
}

class RecordingToDoDaoManager {
  final _$RecordingToDoDaoMixin _db;
  RecordingToDoDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db.attachedDatabase, _db.recordings);
  $$ToDosTableTableManager get toDos =>
      $$ToDosTableTableManager(_db.attachedDatabase, _db.toDos);
  $$RecordingToDosTableTableManager get recordingToDos =>
      $$RecordingToDosTableTableManager(
          _db.attachedDatabase, _db.recordingToDos);
}

mixin _$TimeblockToDoDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $TimeblocksTable get timeblocks => attachedDatabase.timeblocks;
  $ToDosTable get toDos => attachedDatabase.toDos;
  $TimeblockToDosTable get timeblockToDos => attachedDatabase.timeblockToDos;
  TimeblockToDoDaoManager get managers => TimeblockToDoDaoManager(this);
}

class TimeblockToDoDaoManager {
  final _$TimeblockToDoDaoMixin _db;
  TimeblockToDoDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db.attachedDatabase, _db.timeblocks);
  $$ToDosTableTableManager get toDos =>
      $$ToDosTableTableManager(_db.attachedDatabase, _db.toDos);
  $$TimeblockToDosTableTableManager get timeblockToDos =>
      $$TimeblockToDosTableTableManager(
          _db.attachedDatabase, _db.timeblockToDos);
}
