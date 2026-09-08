// Example on how to test your application's database code.
import 'dart:ui';
import 'package:client/database/database.dart';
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

  test('can insert and get timeblocks', () async {
    final now = DateTime.now();
    await database.insertTimeblock(TimeblocksCompanion.insert(
      title: const Value('Meeting'),
      date: now,
      startTime: now,
      endTime: now.add(const Duration(hours: 1)),
    ));

    final result = await database.getAllTimeblocks();
    expect(result.length, 1);
    expect(result.first.title, 'Meeting');
  });

  test('can insert, get, update, and delete projects', () async {
    final projId = await database.insertProject(ProjectsCompanion.insert(
      name: 'Work',
      color: const Color(0xFF2196F3),
    ));

    var projects = await database.getAllProjects();
    expect(projects.length, 1);
    expect(projects.first.id, projId);
    expect(projects.first.name, 'Work');
    expect(projects.first.color, const Color(0xFF2196F3));

    final singleProj = await database.getProjectById(projId);
    expect(singleProj?.name, 'Work');

    await database.updateProject(projects.first.copyWith(name: 'Personal'));
    projects = await database.getAllProjects();
    expect(projects.first.name, 'Personal');

    await database.deleteProject(projId);
    projects = await database.getAllProjects();
    expect(projects.isEmpty, true);
  });

  test('can insert timeblock with projectId foreign key', () async {
    final projId = await database.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final now = DateTime.now();
    final blockId = await database.insertTimeblock(TimeblocksCompanion.insert(
      title: const Value('Coding'),
      date: now,
      startTime: now,
      endTime: now.add(const Duration(hours: 2)),
      projectId: Value(projId),
    ));
    expect(blockId, isPositive);

    final timeblocks = await database.getAllTimeblocks();
    expect(timeblocks.first.projectId, projId);
  });
}
