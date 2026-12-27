// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'timeblock_dao.dart';

// ignore_for_file: type=lint
mixin _$TimeblockDaoMixin on DatabaseAccessor<AppDatabase> {
  $TimeblocksTable get timeblocks => attachedDatabase.timeblocks;
  $ProjectsTable get projects => attachedDatabase.projects;
  $RecordingsTable get recordings => attachedDatabase.recordings;
  $TasksTable get tasks => attachedDatabase.tasks;
  $SettingsTable get settings => attachedDatabase.settings;
  $DeletionsTable get deletions => attachedDatabase.deletions;
  Selectable<Timeblock> selectTimeblocksForDay(DateTime? myDate) {
    return customSelect(
        'SELECT * FROM Timeblocks WHERE (date = ?1 AND weekdays IS NULL) OR (date <= ?1 AND (end_recurrence IS NULL OR end_recurrence >= ?1) AND (recurrence = \'DAILY\' OR (recurrence = \'WEEKLY\' AND weekdays IS NULL AND STRFTIME(\'%w\', date) = STRFTIME(\'%w\', ?1)) OR (recurrence = \'WEEKLY\' AND INSTR(weekdays, SUBSTR(\'SUMOTUWETHFRSA\', STRFTIME(\'%w\', ?1) * 2 + 1, 2)) > 0) OR (recurrence = \'MONTHLY\' AND STRFTIME(\'%d\', date) = STRFTIME(\'%d\', ?1)))) ORDER BY start_time',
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
  $$TimeblocksTableTableManager get timeblocks =>
      $$TimeblocksTableTableManager(_db.attachedDatabase, _db.timeblocks);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$RecordingsTableTableManager get recordings =>
      $$RecordingsTableTableManager(_db.attachedDatabase, _db.recordings);
  $$TasksTableTableManager get tasks =>
      $$TasksTableTableManager(_db.attachedDatabase, _db.tasks);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db.attachedDatabase, _db.settings);
  $$DeletionsTableTableManager get deletions =>
      $$DeletionsTableTableManager(_db.attachedDatabase, _db.deletions);
}
