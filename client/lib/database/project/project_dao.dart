import 'package:drift/drift.dart';

import '../database.dart';
import '../sync_helper.dart';
import '../tables.dart';

part 'project_dao.g.dart';

@DriftAccessor(tables: [Projects])
class ProjectDao extends DatabaseAccessor<AppDatabase> with _$ProjectDaoMixin {
  ProjectDao(super.attachedDatabase);

  Stream<List<Project>> watchAllProjects() {
    return select(projects).watch();
  }

  Future<List<Project>> getAllProjects() {
    return select(projects).get();
  }

  Future<Project?> getProjectById(int id) {
    return (select(projects)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }

  Future<int> addProject({required String name, required Color color}) async {
    return db.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: name,
        color: color,
      ),
    );
  }

  Future<int> insertProject(ProjectsCompanion entry) {
    if (!entry.syncId.present || entry.syncId.value.isEmpty) {
      final syncId = calculateSyncId(entry);
      entry = entry.copyWith(syncId: Value(syncId));
    }
    return into(projects).insert(entry);
  }

  Future<bool> updateProject(Insertable<Project> entry) {
    final id = getEntryId(entry);
    return (update(projects)..where((tbl) => tbl.id.equals(id)))
        .write(prepareForUpdate(entry))
        .then((rows) => rows > 0);
  }

  Future<int> deleteProject(int id) {
    return (delete(projects)..where((tbl) => tbl.id.equals(id))).go();
  }
}
