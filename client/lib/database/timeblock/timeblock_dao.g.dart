// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'timeblock_dao.dart';

// ignore_for_file: type=lint
mixin _$TimeblockDaoMixin on DatabaseAccessor<AppDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $TimeblocksTable get timeblocks => attachedDatabase.timeblocks;
  $RecordingsTable get recordings => attachedDatabase.recordings;
  $TasksTable get tasks => attachedDatabase.tasks;
  $SyncStatesTable get syncStates => attachedDatabase.syncStates;
  $DeletionsTable get deletions => attachedDatabase.deletions;
  Selectable<Timeblock> selectTimeblocksForDay(DateTime? myDate) {
    return customSelect(
        'SELECT * FROM Timeblocks WHERE date = ?1 OR(date <= ?1 AND(end_recurrence IS NULL OR end_recurrence >= ?1)AND(recurrence = \'daily\' OR(recurrence = \'weekly\' AND STRFTIME(\'%w\', date) = STRFTIME(\'%w\', ?1))))ORDER BY start_time',
        variables: [
          Variable<String>(
              $TimeblocksTable.$converterendRecurrencen.toSql(myDate))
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
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db.attachedDatabase, _db.tasks);
  $$SyncStatesTableTableManager get syncStates =>
      $$SyncStatesTableTableManager(_db.attachedDatabase, _db.syncStates);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db.attachedDatabase, _db.deletions);
}
