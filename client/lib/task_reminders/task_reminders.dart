import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';

/// Reminders of tasks ([Task.reminderDate]), shown as notifications by the platform specific code:
/// - iOS: scheduled together with the floating notifications, see `ios_floating_notification.dart`
///   (iOS only keeps a limited number of scheduled notifications)
/// - Android: scheduled by `android_floating_notification.dart`
/// - Desktop platforms: shown by a timer while the app is running, see `desktop_task_reminders.dart`
///
/// Only open tasks that are not team tasks have reminders (the option is hidden for team tasks,
/// and team tasks are shared with all members).

/// Prefix of the keys of reminder notifications (also their payload)
const _keyPrefix = 'task';

/// Id of the button of a reminder notification that marks the task as done
const markTaskDoneActionId = 'mark_task_done';

/// The reminder of [task] (which has a [Task.reminderDate]) in [project]
class TaskReminder {
  final Task task;
  final Project? project;

  const TaskReminder(this.task, this.project);

  DateTime get time => task.reminderDate!;

  /// Identifies the notification. Changes whenever its time or content changes, so the notification is rescheduled
  String get key => [
    _keyPrefix,
    task.syncIdHash,
    time.millisecondsSinceEpoch,
    _hash([task.title, project?.name ?? '', task.dueDate?.toIso8601String() ?? ''].join('\n')),
  ].join('|');

  String get title => task.title;

  /// The project and the due date of the task
  String? body(AppLocalizations l10n) {
    final dueDate = task.dueDate;
    final parts = [
      if (project case final project?) project.name,
      if (dueDate != null) l10n.taskDueOn(DateFormat.yMMMd().format(dueDate)),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

/// Whether [key] is the [TaskReminder.key] of a reminder notification
bool isTaskReminderKey(String? key) => key != null && key.startsWith('$_keyPrefix|');

/// The syncIdHash of the task of a [TaskReminder.key], or null if [key] is not one
String? taskSyncIdHashOfReminderKey(String? key) {
  if (!isTaskReminderKey(key)) return null;
  final parts = key!.split('|');
  return parts.length == 4 ? parts[1] : null;
}

/// The reminders after [now], the earliest first (at most [limit])
Future<List<TaskReminder>> listUpcomingTaskReminders(AppDatabase db, DateTime now, {int? limit}) async {
  var tasks = await db.taskDao.getUpcomingReminderTasks(now);
  if (limit != null && tasks.length > limit) tasks = tasks.sublist(0, limit);
  if (tasks.isEmpty) return const [];
  final projects = {for (final project in await db.projectDao.getAllProjects()) project.syncIdHash: project};
  return [for (final task in tasks) TaskReminder(task, projects[task.projectHashId])];
}

/// Marks the task of the reminder notification with [key] as done (the "Mark as done" button of the notification)
Future<void> markTaskDoneFromReminder(AppDatabase db, String key) async {
  final syncIdHash = taskSyncIdHashOfReminderKey(key);
  if (syncIdHash == null) return;
  final task = await db.taskDao.getEntryBySyncIdHash(syncIdHash);
  if (task != null && !task.isDone) {
    await db.taskDao.setTaskDone(task, true);
  }
}

/// Emits whenever the reminders may have changed, so the notifications are rescheduled
final reminderTasksProvider = StreamProvider<List<Task>>((ref) {
  return ref.watch(AppDatabase.provider).taskDao.watchReminderTasks();
});

/// 32 bit FNV-1a hash of [text] (String.hashCode is not guaranteed to stay the same between app starts)
int _hash(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}
