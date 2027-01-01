import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';

import 'helpers/test_database.dart';

/// The indexes were added in version 11
void dropSyncIdHashIndexes(sqlite.Database raw) {
  for (final table in ['projects', 'timeblocks', 'recordings', 'tasks']) {
    raw.execute('DROP INDEX ${table}_sync_id_hash');
  }
}

/// hasReminder replaced hasFloatingNotification in version 12
void restoreFloatingNotificationColumn(sqlite.Database raw) {
  raw.execute('ALTER TABLE timeblocks DROP COLUMN has_reminder');
  raw.execute('ALTER TABLE timeblocks ADD COLUMN has_floating_notification INTEGER NOT NULL DEFAULT 0 CHECK (has_floating_notification IN (0, 1))');
}

void main() {
  test('a database with schema version 9 (v0.2.x) is migrated and keeps its entries', () async {
    final raw = sqlite.sqlite3.openInMemory();
    addTearDown(raw.close);
    AppDatabase open() => AppDatabase.forTesting(DatabaseConnection(NativeDatabase.opened(raw, closeUnderlyingOnClose: false)));

    final old = open();
    final project = await addTestProject(old);
    await old.timeblockDao.addTimeblock(
      description: 'Review',
      date: DateTime(2026, 10, 20),
      startTime: const TimeOfDay(hour: 9, minute: 0),
      endTime: const TimeOfDay(hour: 10, minute: 0),
      recurrence: recurrenceWeekly,
      projectHashId: project,
    );
    await old.recordingDao.startRecording(projectHashId: project, now: DateTime(2026, 10, 20, 9));
    final lastChange = (await old.timeblockDao.getAllTimeblocks()).single.lastChange;
    await old.close();
    dropSyncIdHashIndexes(raw);
    restoreFloatingNotificationColumn(raw);
    raw.execute('ALTER TABLE timeblocks DROP COLUMN weekdays');
    raw.execute('PRAGMA user_version = 9');

    // Also validates the schema (see AppDatabase.migration)
    final db = open();
    final block = (await db.timeblockDao.getAllTimeblocks()).single;
    expect(block.description, 'Review');
    expect(block.weekdays, isNull);
    expect(block.lastChange, lastChange);
    expect(await db.recordingDao.getAllRecordings(), hasLength(1));
    expect(await db.projectDao.getAllProjects(), hasLength(1));
    expect(raw.select('PRAGMA user_version').single.values.single, 12);
    await db.close();
  });

  test('duplicates are removed when migrating to version 11, the newest entries are kept', () async {
    final raw = sqlite.sqlite3.openInMemory();
    addTearDown(raw.close);
    AppDatabase open() => AppDatabase.forTesting(DatabaseConnection(NativeDatabase.opened(raw, closeUnderlyingOnClose: false)));

    final old = open();
    final project = await addTestProject(old);
    await old.taskDao.addTask(title: 'Task', projectHashId: project);
    await old.close();
    dropSyncIdHashIndexes(raw);
    restoreFloatingNotificationColumn(raw);
    raw.execute("INSERT INTO projects (name, color, sync_id_hash, last_change) SELECT 'Newer', color, sync_id_hash, last_change + 10 FROM projects");
    raw.execute("INSERT INTO tasks (title, project_hash_id, sync_id_hash, last_change) SELECT 'Older', project_hash_id, sync_id_hash, last_change - 10 FROM tasks");
    raw.execute("INSERT INTO tasks (title, project_hash_id) VALUES ('No hash 1', '$project'), ('No hash 2', '$project')");
    raw.execute('PRAGMA user_version = 10');

    final db = open();
    expect((await db.projectDao.getAllProjects()).map((project) => project.name), ['Newer']);
    // Removing the duplicate of the project does not delete its tasks
    final tasks = await db.taskDao.getAllTasks();
    expect(tasks.map((task) => task.title), unorderedEquals(['Task', 'No hash 1', 'No hash 2']));
    expect(tasks.map((task) => task.syncIdHash).toSet(), hasLength(3));
    // Deleting a project still deletes its tasks
    await db.projectDao.deleteEntry((await db.projectDao.getAllProjects()).single.id);
    expect(await db.taskDao.getAllTasks(), isEmpty);
    await db.close();
  });

  test('the floating notification setting of timeblocks is replaced by the reminder in version 12', () async {
    final raw = sqlite.sqlite3.openInMemory();
    addTearDown(raw.close);
    AppDatabase open() => AppDatabase.forTesting(DatabaseConnection(NativeDatabase.opened(raw, closeUnderlyingOnClose: false)));

    final old = open();
    await old.timeblockDao.addTimeblock(
      description: 'Review',
      date: DateTime(2026, 10, 20),
      startTime: const TimeOfDay(hour: 9, minute: 0),
      endTime: const TimeOfDay(hour: 10, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: await addTestProject(old),
    );
    await old.close();
    restoreFloatingNotificationColumn(raw);
    raw.execute('UPDATE timeblocks SET has_floating_notification = 1');
    raw.execute('PRAGMA user_version = 11');

    final db = open();
    final block = (await db.timeblockDao.getAllTimeblocks()).single;
    expect(block.description, 'Review');
    expect(block.hasReminder, isFalse);
    final columns = raw.select('PRAGMA table_info(timeblocks)').map((row) => row['name']);
    expect(columns, isNot(contains('has_floating_notification')));
    // Timeblocks can still be changed
    await db.timeblockDao.updateTimeblock(block.copyWith(hasReminder: true));
    expect((await db.timeblockDao.getAllTimeblocks()).single.hasReminder, isTrue);
    await db.close();
  });

  test('entries with the same content get the same syncIdHash on different clients', () async {
    expect(await addTestProject(createTestDatabase()), await addTestProject(createTestDatabase()));
  });
}
