import 'package:drift/drift.dart';

import '../../constants.dart';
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

  /// Watches the team projects (if [isTeam] is true) or the personal projects
  Stream<List<Project>> watchProjects({required bool isTeam}) {
    return (select(projects)..where((tbl) => tbl.isTeam.equals(isTeam))).watch();
  }

  /// Whether entries of [table] can be added to the project [projectId] (see [TeamState.canCreate]).
  /// Always true for personal projects.
  Future<bool> canCreateIn(int projectId, String table) async {
    final project = await getProjectById(projectId);
    if (project == null || !project.isTeam) {
      return true;
    }
    return (await db.teamStates.getTeamState()).canCreate(table);
  }

  /// Deletes all team projects (and their entries). The deletions are synced to the other devices of the user.
  Future<void> deleteTeamProjects() {
    return transaction(() async {
      final teamProjects = await (select(projects)..where((tbl) => tbl.isTeam.equals(true))).get();
      for (final project in teamProjects) {
        await deleteEntry(project.id);
      }
    });
  }

  Future<List<Project>> getAllProjects() {
    return select(projects).get();
  }

  Future<Project?> getProjectById(int id) {
    return (select(projects)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();
  }
  Stream<Project?> watchProjectById(int id) {
    return (select(projects)..where((tbl) => tbl.id.equals(id))).watchSingleOrNull();
  }
  Future<Project?> getProjectBySyncIdHash(String syncIdHash) {
    return (select(projects)..where((tbl) => tbl.syncIdHash.equals(syncIdHash))).getSingleOrNull();
  }

  Future<int> addProject({
    required String name,
    required Color color,
    String defaultPaymentType = paymentTypeNone,
    int? defaultPayment,
    bool isTeam = false,
  }) async {
    return db.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: name,
        color: color,
        defaultPaymentType: Value(defaultPaymentType),
        defaultPayment: Value(defaultPayment),
        isTeam: Value(isTeam),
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

  Future<bool> updateProject(Project entry, [bool silent = false]) {
    return update(projects).replace(silent ? entry : entry.toCompanion(true).copyWith(lastChange: Value.absent()));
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
  TableInfo<SyncableTable, Project> getTableInfo() {
    return projects;
  }
}
