import 'package:time_squirrel_client/database/project/project_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final allProjectsProvider = StreamProvider<List<Project>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchAllProjects();
});

/// Projects that are not shared with the team
final personalProjectsProvider = StreamProvider<List<Project>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchProjects(isTeam: false);
});

final teamProjectsProvider = StreamProvider<List<Project>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchProjects(isTeam: true);
});

final allProjectsMapProvider = StreamProvider<Map<String, Project>>((ref) async* {
  final projects = await ref.watch(allProjectsProvider.future);
  yield {for (final project in projects) project.syncIdHash: project};
});

/// The project with the syncIdHash [projectHashId]
final projectProvider = StreamProvider.family<Project?, String>((ref, projectHashId) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchProjectBySyncIdHash(projectHashId);
});

ProjectDao getProjectDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.projectDao;
}
