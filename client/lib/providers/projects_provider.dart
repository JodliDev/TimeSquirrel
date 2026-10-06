import 'package:time_squirrel_client/database/project/project_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final allProjectsProvider = StreamProvider<List<Project>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.projectDao.watchAllProjects();
});

ProjectDao getProjectDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.projectDao;
}
