// Example on how to test your application's database code.
import 'package:flutter/material.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

  test('can insert, get, update, and delete projects', () async {
    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Work',
      color: const Color(0xFF2196F3),
    ));

    var projects = await database.projectDao.getAllProjects();
    expect(projects.length, 1);
    expect(projects.first.id, projId);
    expect(projects.first.name, 'Work');
    expect(projects.first.color, const Color(0xFF2196F3));

    final singleProj = await database.projectDao.getProjectById(projId);
    expect(singleProj?.name, 'Work');

    await database.projectDao.updateProject(projects.first.copyWith(name: 'Personal'));
    projects = await database.projectDao.getAllProjects();
    expect(projects.first.name, 'Personal');

    await database.projectDao.deleteProject(projId);
    projects = await database.projectDao.getAllProjects();
    expect(projects.isEmpty, true);
  });

  test('can insert timeblock with projectId foreign key', () async {
    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final now = DateTime.now();
    final blockId = await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      title: const Value('Coding'),
      date: now,
      startTime: now,
      endTime: now.add(const Duration(hours: 2)),
      color: Colors.white,
      recurrence: recurrenceNone,
      projectId: projId,
    ));
    expect(blockId, isPositive);

    final timeblocks = await database.timeblockDao.getAllTimeblocks();
    expect(timeblocks.length, 1);
    expect(timeblocks.first.title, 'Coding');
    expect(timeblocks.first.projectId, projId);
  });
}
