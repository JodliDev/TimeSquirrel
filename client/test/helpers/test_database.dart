import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Color;
import 'package:time_squirrel_client/database/database.dart';

/// Creates an empty in-memory database that is closed after the current test, also if the test fails.
/// Can be called in `setUp()` or in a test.
AppDatabase createTestDatabase() {
  final db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  addTearDown(db.close);
  return db;
}

/// Adds a project to [db] and returns its syncIdHash
Future<String> addTestProject(
  AppDatabase db, {
  String name = 'Development',
  Color color = const Color(0xFF4CAF50),
  bool isTeam = false,
}) async {
  final id = await db.projectDao.addProject(name: name, color: color, isTeam: isTeam);
  return (await db.projectDao.getProjectById(id))!.syncIdHash;
}

/// Inserts [project] into [db] and returns its syncIdHash
Future<String> insertTestProject(AppDatabase db, ProjectsCompanion project) async {
  final id = await db.projectDao.insertProject(project);
  return (await db.projectDao.getProjectById(id))!.syncIdHash;
}
