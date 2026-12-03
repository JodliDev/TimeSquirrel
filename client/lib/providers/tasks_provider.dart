import 'package:time_squirrel_client/database/task/task_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

/// All tasks of a project, regardless of their begin date
final tasksForProjectProvider = StreamProvider.family<List<Task>, int>((ref, projectId) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchTasksForProject(projectId);
});

/// Tasks of [projectId] that have begun on [day] (see [Task.beginDate])
final visibleTasksForProjectProvider = StreamProvider.family<List<Task>, ({int projectId, DateTime day})>((ref, key) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchTasksForProject(key.projectId, visibleOn: key.day);
});

TaskDao getTaskDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.taskDao;
}
