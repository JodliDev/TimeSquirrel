import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';

import 'helpers/test_database.dart';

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
    expect(raw.select('PRAGMA user_version').single.values.single, 10);
    await db.close();
  });
}
