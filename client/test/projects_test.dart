import 'package:client/database/database.dart';
import 'package:client/providers/projects_provider.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late ProjectsNotifier notifier;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
    notifier = ProjectsNotifier(database);
  });

  tearDown(() => database.close());

  group('ProjectsNotifier & Provider CRUD', () {
    test('can add and fetch projects', () async {
      final id = await notifier.addProject(
        name: 'Website Redesign',
        color: Colors.deepPurple,
      );

      final projects = await database.getAllProjects();
      expect(projects.length, 1);
      expect(projects.first.id, id);
      expect(projects.first.name, 'Website Redesign');
      expect(projects.first.color.toARGB32(), Colors.deepPurple.toARGB32());
    });

    test('can update a project', () async {
      final id = await notifier.addProject(
        name: 'Alpha',
        color: Colors.teal,
      );

      final project = (await database.getAllProjects()).first;
      final updated = project.copyWith(name: 'Beta', color: Colors.indigo);

      final success = await notifier.updateProject(updated);
      expect(success, isTrue);

      final fetched = await database.getProjectById(id);
      expect(fetched?.name, 'Beta');
      expect(fetched?.color.toARGB32(), Colors.indigo.toARGB32());
    });

    test('can delete a project', () async {
      final id = await notifier.addProject(
        name: 'Temporary Project',
        color: Colors.red,
      );

      expect((await database.getAllProjects()).length, 1);
      final deleted = await notifier.deleteProject(id);
      expect(deleted, 1);
      expect(await database.getAllProjects(), isEmpty);
    });
  });
}
