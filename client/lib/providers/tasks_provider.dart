import 'package:time_squirrel_client/database/task/task_dao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../database/database.dart';

/// All tasks of the project with the syncIdHash [projectHashId], regardless of their begin date
final tasksForProjectProvider = StreamProvider.family<List<Task>, String>((ref, projectHashId) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchTasksForProject(projectHashId);
});

/// Tasks of [projectHashId] that have begun on [day] (see [Task.beginDate])
final visibleTasksForProjectProvider = StreamProvider.family<List<Task>, ({String projectHashId, DateTime day})>((ref, key) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchTasksForProject(key.projectHashId, visibleOn: key.day);
});

TaskDao getTaskDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.taskDao;
}

/// All tasks, sorted by [Task.sortOrder]
final allTasksProvider = StreamProvider<List<Task>>((ref) {
  final db = ref.watch(AppDatabase.provider);
  return db.taskDao.watchAllTasks();
});
