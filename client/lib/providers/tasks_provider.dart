import 'package:time_squirrel_client/database/task/task_dao.dart';
import 'package:clock/clock.dart';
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

/// Value of [removeDoneTasksAfterProvider] that keeps completed tasks
const removeDoneTasksNever = -1;

/// How many seconds after their completion done tasks are deleted when the app starts
/// (see [removeDoneTasksOnStartProvider]), or [removeDoneTasksNever]. Immediately (0) by default
final removeDoneTasksAfterProvider = AsyncNotifierProvider<RemoveDoneTasksAfterNotifier, int>(RemoveDoneTasksAfterNotifier.new);

class RemoveDoneTasksAfterNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    final saved = await ref.watch(AppDatabase.provider).settingsDao.loadString(SettingsKey.removeDoneTasksAfter);
    final seconds = int.tryParse(saved ?? '');
    return seconds == null || (seconds < 0 && seconds != removeDoneTasksNever) ? 0 : seconds;
  }

  Future<void> set(int seconds) async {
    state = AsyncData(seconds);
    await ref.read(AppDatabase.provider).settingsDao.saveInt(SettingsKey.removeDoneTasksAfter, seconds);
  }
}

/// Deletes the done tasks that were completed longer ago than [removeDoneTasksAfterProvider] once when the app starts
/// (see [TaskDao.deleteDoneTasks]). Changing the setting does not delete anything before the next start
final removeDoneTasksOnStartProvider = FutureProvider<void>((ref) async {
  final seconds = await ref.read(removeDoneTasksAfterProvider.future);
  if (seconds != removeDoneTasksNever) {
    final completedBefore = clock.now().subtract(Duration(seconds: seconds));
    await ref.read(AppDatabase.provider).taskDao.deleteDoneTasks(completedBefore: completedBefore);
  }
});

TaskDao getTaskDb(WidgetRef ref) {
  final db = ref.read(AppDatabase.provider);
  return db.taskDao;
}
