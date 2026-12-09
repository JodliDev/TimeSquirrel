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

final allProjectsMapProvider = StreamProvider<Map<int, Project>>((ref) async* {
  final projects = await ref.watch(allProjectsProvider.future);
  yield {for (final project in projects) project.id: project};
});

final projectProvider = StreamProvider.family<Project?, int>((ref, projectId) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchProjectById(projectId);
});

ProjectDao getProjectDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.projectDao;
}
