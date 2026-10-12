import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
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

  Future<Project?> getProjectBySyncId(String syncId) {
    return (select(projects)..where((tbl) => tbl.syncId.equals(syncId))).getSingleOrNull();
  }

  Future<List<Project>> getProjectsChangedAfter(DateTime? lastSync) {
    if (lastSync == null) {
      return getAllProjects();
    }
    return (select(projects)..where((tbl) => tbl.lastChange.isBiggerThanValue(lastSync))).get();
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
    return update(projects).replace(entry);
  }

  Future<int> deleteProject(int id) {
    return (delete(projects)..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<void> upsertSyncedProject(Project serverProject) async {
    if (serverProject.syncId.isEmpty) return;
    final existing = await getProjectBySyncId(serverProject.syncId);
    if (existing == null) {
      await into(projects).insert(
        ProjectsCompanion.insert(
          name: serverProject.name,
          color: serverProject.color,
          syncId: Value(serverProject.syncId),
          lastChange: Value(serverProject.lastChange),
        ),
      );
    } else if (existing.lastChange.isBefore(serverProject.lastChange)) {
      await (update(projects)..where((tbl) => tbl.syncId.equals(serverProject.syncId))).write(
        ProjectsCompanion(
          name: Value(serverProject.name),
          color: Value(serverProject.color),
          lastChange: Value(serverProject.lastChange),
        ),
      );
    }
  }
}
