import 'package:time_squirrel_client/database/database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

  group('ProjectsNotifier & Provider CRUD', () {
    test('can add and fetch projects', () async {
      final id = await database.projectDao.addProject(
        name: 'Website Redesign',
        color: Colors.deepPurple,
      );

      final projects = await database.projectDao.getAllProjects();
      expect(projects.length, 1);
      expect(projects.first.id, id);
      expect(projects.first.name, 'Website Redesign');
      expect(projects.first.color.toARGB32(), Colors.deepPurple.toARGB32());
    });

    test('can update a project', () async {
      final id = await database.projectDao.addProject(
        name: 'Alpha',
        color: Colors.teal,
      );

      final project = (await database.projectDao.getAllProjects()).first;
      final updated = project.copyWith(name: 'Beta', color: Colors.indigo);

      final success = await database.projectDao.updateProject(updated);
      expect(success, isTrue);

      final fetched = await database.projectDao.getProjectById(id);
      expect(fetched?.name, 'Beta');
      expect(fetched?.color.toARGB32(), Colors.indigo.toARGB32());
    });

    test('can delete a project', () async {
      final id = await database.projectDao.addProject(
        name: 'Temporary Project',
        color: Colors.red,
      );

      expect((await database.projectDao.getAllProjects()).length, 1);
      final deleted = await database.projectDao.deleteEntry(id);
      expect(deleted, 1);
      expect(await database.projectDao.getAllProjects(), isEmpty);
      final deletions = await database.select(database.deletions).get();
      expect(deletions.length, 1);
      expect(deletions.first.table, 'projects');
    });
  });
}
