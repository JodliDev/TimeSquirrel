import 'package:drift/drift.dart';

import '../../methods.dart';
import '../database.dart';
import '../syncable_dao.dart';
import '../tables.dart';

part 'project_dao.g.dart';

@DriftAccessor(tables: [Projects])
class ProjectDao extends DatabaseAccessor<AppDatabase> with _$ProjectDaoMixin, SyncableDao<Project> {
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

  @override
  Future<Project> getFromJson(Map<String, dynamic> map) async {
    return Project.fromJson(map);
  }

  @override
  Future<Map<String, dynamic>> mapToJson(Project entry) async {
    return entry.toJson();
  }

  @override
  UpdateCompanion<Project> getCompanion(Project entry) {
    return entry.toCompanion(false).copyWith(id: Value.absent());
  }

  @override
  DateTime getLastChange(Project entry) {
    return entry.lastChange;
  }

  @override
  String getSyncId(Project entry) {
    return entry.syncId;
  }

  @override
  TableInfo<AutoIncrementingPrimaryKey, Project> getTableInfo() {
    return projects;
  }
}
