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
  Future<Project?> getProjectBySyncIdHash(String syncIdHash) {
    return (select(projects)..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).getSingleOrNull();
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
    if (!entry.syncIdHash.present || entry.syncIdHash.value.isEmpty) {
      final syncIdHash = calculateSyncIdHash(entry);
      entry = entry.copyWith(syncIdHash: Value(syncIdHash));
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
  String getSyncIdHash(Project entry) {
    return entry.syncIdHash;
  }

  @override
  TableInfo<AutoIncrementingPrimaryKey, Project> getTableInfo() {
    return projects;
  }
}
