import 'package:time_squirrel_client/database/task/task_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

final tasksForProjectProvider = StreamProvider.family<List<Task>, int>((ref, projectId) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchTasksForProject(projectId);
});

TaskDao getTaskDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.taskDao;
}
