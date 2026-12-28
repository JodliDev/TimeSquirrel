import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late String project;

  setUp(() async {
    db = createTestDatabase();
    project = await addTestProject(db);
  });

  Future<int> addTask() => withClock(Clock.fixed(DateTime(2026)), () => db.taskDao.addTask(title: 'Task', projectHashId: project));

  Future<int> addBlock({String description = 'Block', String recurrence = recurrenceNone, String? overrideFor}) =>
      db.timeblockDao.addTimeblock(
        description: description,
        date: DateTime(2026, 10, 20),
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        recurrence: recurrence,
        projectHashId: project,
        overrideFor: overrideFor,
      );

  Future<int> addRecording() => db.recordingDao.insertRecording(RecordingsCompanion.insert(
        projectHashId: project,
        date: DateTime(2026, 10, 20),
        startTime: const WallTime(hour: 9, minute: 0),
        endTime: const Value(WallTime(hour: 10, minute: 0)),
      ));

  test('adding an identical entry returns the existing one', () async {
    expect(await addTestProject(db), project);
    expect(await addTask(), await addTask());
    expect(await addBlock(), await addBlock());
    expect(await addRecording(), await addRecording());

    expect(await db.projectDao.getAllProjects(), hasLength(1));
    expect(await db.taskDao.getAllTasks(), hasLength(1));
    expect(await db.timeblockDao.getAllTimeblocks(), hasLength(1));
    expect(await db.recordingDao.getAllRecordings(), hasLength(1));
  });

  test('entries of a team project are identical as well', () async {
    project = await addTestProject(db, name: 'Team', isTeam: true);
    expect(await addTask(), await addTask());
    expect((await db.taskDao.getAllTasks()).single.isTeam, true);
  });

  test('an entry can be added again after the first one was changed', () async {
    Future<void> rename(String syncIdHash, String name) async => db.projectDao
        .updateProject((await db.projectDao.getProjectBySyncIdHash(syncIdHash))!.copyWith(name: name));

    await rename(project, 'Renamed');
    final second = await addTestProject(db);
    expect(second, isNot(project));
    // The second one is identical again
    expect(await addTestProject(db), second);
    await rename(second, 'Renamed too');
    expect({project, second}, isNot(contains(await addTestProject(db))));

    expect((await db.projectDao.getAllProjects()).map((p) => p.name), ['Renamed', 'Renamed too', 'Development']);
  });

  test('a second override on the same day replaces the first one', () async {
    final series = (await db.timeblockDao.getTimeblock(await addBlock(recurrence: recurrenceDaily)))!;
    final first = await addBlock(description: 'First', overrideFor: series.syncIdHash);
    await db.timeblockDao.markUploaded((await db.timeblockDao.getTimeblock(first))!);

    expect(await addBlock(description: 'Second', overrideFor: series.syncIdHash), first);

    final override = (await db.timeblockDao.getTimeblock(first))!;
    expect(override.description, 'Second');
    expect(override.needsUpload, true);
    expect(await db.timeblockDao.getAllTimeblocks(), hasLength(2));
  });
}
