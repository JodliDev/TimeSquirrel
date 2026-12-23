import 'package:clock/clock.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/settings/settings_dao.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../widgets/payment_form_field.dart';

/// Data shown by the home screen widgets (Android: `android/app/src/main/kotlin/.../widgets`, iOS: `ios/TimeSquirrelWidgets`).
///
/// The widgets can not access the database, so the app writes everything they need as one JSON snapshot.
/// The widgets work out themselves what to show at a given time (like `_RecordingControls` of the home screen):
/// the running recording, otherwise the project chosen for the widget, otherwise the project of the active timeblock,
/// otherwise the project that was selected last in the recording controls (see [SettingsKey.lastRecordingProject]).
/// The tasks widget keeps the project chosen for it during a recording of another project.
/// So the snapshot contains the timeblocks of the next days instead of only the current one.
/// The agenda widget lists the timeblocks that did not end yet, the day, week and month
/// widgets all timeblocks of the current day, week and month.
///
/// Keep the keys in sync with `WidgetSnapshot.kt` and `WidgetSnapshot.swift`.
const homeWidgetSnapshotKey = 'snapshot';
const homeWidgetSnapshotVersion = 1;

/// Number of days (starting today) whose timeblocks are part of the snapshot. As the snapshot is only written while the
/// app runs, this is also how long the widgets know the timeblocks without the app being opened
const homeWidgetDaysAhead = 42;

/// Number of days before the current month whose timeblocks are part of the snapshot: enough for the first week of the
/// month (and the current week), whatever the first day of the week is
const homeWidgetDaysBeforeMonth = 6;

/// Uri scheme of the actions of the widgets (hosts are lower case, as Uri normalizes them).
/// They are handled in the background by [handleHomeWidgetAction]: the widgets do not open the app
/// (except for [homeWidgetAddTaskHost] and [homeWidgetShowTimeHost]).
const homeWidgetScheme = 'timesquirrel';

/// Starts a recording for the query parameter `project`, or stops the running recording
const homeWidgetToggleRecordingHost = 'toggle-recording';

/// Marks the task with the syncIdHash in the query parameter `task` as done or not done
const homeWidgetToggleTaskHost = 'toggle-task';

/// Opens the app with the dialog to add a task to the query parameter `project`. Only used on iOS, where widgets can not
/// show the dialog themselves (see `AddTaskActivity.kt` for Android)
const homeWidgetAddTaskHost = 'add-task';

/// Opens the app with the day view of the calendar at the query parameter `time` (milliseconds since the epoch)
const homeWidgetShowTimeHost = 'show-time';

/// Builds the snapshot that the home screen widgets show (see [homeWidgetSnapshotKey]).
Future<Map<String, dynamic>> buildHomeWidgetSnapshot(AppDatabase db, AppLocalizations l10n, [DateTime? now]) async {
  final current = now ?? clock.now();
  final today = normalizeDate(current);
  final ownUserId = (await db.syncStates.getSyncState())?.userId;
  final team = await db.teamStates.getTeamState();

  final recordingJoin = await db.recordingDao.selectActiveRecording(current, ownUserId).getSingleOrNull();
  final recording = recordingJoin?.readTable(db.recordings);

  final timeblocks = <Map<String, dynamic>>[];
  final blocksByDay = timeblocksByDay(
    await db.timeblockDao.getAllTimeblocks(),
    DateTime(today.year, today.month, 1 - homeWidgetDaysBeforeMonth),
    homeWidgetDaysBeforeMonth + today.day - 1 + homeWidgetDaysAhead,
  );
  for (final MapEntry(key: day, value: blocks) in blocksByDay.entries) {
    for (final block in blocks) {
      final start = combineDateAndTime(day, block.startTime);
      final end = combineDateAndTime(day, block.endTime);
      // Blocks ending at midnight are never active (see findActiveTimeblock)
      if (!end.isAfter(start)) continue;
      timeblocks.add({
        'project': block.projectHashId,
        'description': _nullIfEmpty(block.description),
        'start': start.millisecondsSinceEpoch,
        'end': end.millisecondsSinceEpoch,
      });
    }
  }

  final projects = [...await db.projectDao.getAllProjects()]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final tasks = await db.taskDao.getAllTasks();
  final lastSelectedProject = await db.settingsDao.loadString(SettingsKey.lastRecordingProject);
  final tasksByProject = <String, List<Task>>{};
  for (final task in tasks) {
    tasksByProject.putIfAbsent(task.projectHashId, () => []).add(task);
  }

  return {
    'version': homeWidgetSnapshotVersion,
    // Language of the texts, for the dates that the widgets format
    'locale': l10n.localeName,
    // As DateTime.weekday. Null if the user did not choose one, then the widgets use the one of the device
    'firstDayOfWeek': await db.settingsDao.loadInt(SettingsKey.firstDayOfWeek),
    'created': current.millisecondsSinceEpoch,
    'recording': recording == null ? null : {
      'project': recording.projectHashId,
      'description': _nullIfEmpty(recording.description),
      'payment': formatPaymentLabel(l10n, recording.paymentType, recording.payment),
      'start': recording.timerStartDateTime.millisecondsSinceEpoch,
      'canStop': team.canEdit(ownUserId: ownUserId, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId),
    },
    'timeblocks': timeblocks,
    // Only if it still exists
    'lastSelectedProject': projects.any((project) => project.syncIdHash == lastSelectedProject) ? lastSelectedProject : null,
    'projects': [
      for (final project in projects)
        {
          'id': project.syncIdHash,
          'name': project.name,
          'color': project.color.toARGB32(),
          'payment': formatPaymentLabel(l10n, project.defaultPaymentType, project.defaultPayment),
          'canStart': !project.isTeam || team.canCreate(recordingsTable),
          'tasks': [
            for (final task in tasksByProject[project.syncIdHash] ?? const <Task>[])
              {
                'id': task.syncIdHash,
                'title': task.title,
                'done': task.isDone,
                // The widgets group the tasks by tag
                'tags': task.tags,
                // Tasks are only shown from this day on (null: always)
                'begin': task.beginDate == null ? null : formatDate(task.beginDate!),
                'canEdit': team.canEdit(ownUserId: ownUserId, table: tasksTable, isTeam: task.isTeam, userId: task.userId),
              },
          ],
        },
    ],
    'strings': {
      'appTitle': l10n.appTitle,
      'startRecording': l10n.startRecording,
      'stopRecording': l10n.stopRecording,
      'nothingActive': l10n.nothingActive,
      'tasks': l10n.tasks,
      'noTasks': l10n.homeWidgetNoTasks,
      'addTask': l10n.addTask,
      'agenda': l10n.homeWidgetAgenda,
      'noTimeblocks': l10n.homeWidgetNoTimeblocks,
      'allProjects': l10n.allProjects,
      'today': l10n.today,
      'tomorrow': l10n.homeWidgetTomorrow,
      'automatic': l10n.homeWidgetAutomaticProject,
      'automaticDescription': l10n.homeWidgetAutomaticProjectDescription,
    },
  };
}

/// The payment as shown by the widgets (e.g. "Hourly rate: 50"), null without a payment
String? formatPaymentLabel(AppLocalizations l10n, String paymentType, int? payment) {
  if (paymentType == paymentTypeNone) return null;
  final name = switch (paymentType) {
    paymentTypeHourly => l10n.hourlyRate,
    paymentTypePerTask => l10n.paymentPerTask,
    _ => paymentTypeName(l10n, paymentType),
  };
  return payment == null ? name : '$name: $payment';
}

String? _nullIfEmpty(String? value) => value == null || value.isEmpty ? null : value;

/// The times at which the widgets show something else without the database changing: when a timeblock starts or ends
/// (which changes the project of widgets without a chosen project) and at midnight (tasks with a begin date).
List<DateTime> homeWidgetUpdateTimes(Map<String, dynamic> snapshot, DateTime now) {
  final times = <DateTime>{};
  for (final block in snapshot['timeblocks'] as List) {
    times.add(DateTime.fromMillisecondsSinceEpoch(block['start'] as int));
    times.add(DateTime.fromMillisecondsSinceEpoch(block['end'] as int));
  }
  final today = normalizeDate(now);
  for (var dayOffset = 1; dayOffset <= homeWidgetDaysAhead; dayOffset++) {
    times.add(addDays(today, dayOffset));
  }
  return (times.where((time) => time.isAfter(now)).toList()..sort());
}

/// Handles a button of a home screen widget (see [homeWidgetToggleRecordingHost] and [homeWidgetToggleTaskHost]).
/// Works like the recording controls of the home screen, but can not show dialogs:
/// actions the user is not allowed to do (in team projects) are ignored.
/// Returns whether [uri] was a known action.
Future<bool> handleHomeWidgetAction(AppDatabase db, Uri uri, [DateTime? now]) async {
  if (uri.scheme != homeWidgetScheme) return false;
  final current = now ?? clock.now();

  switch (uri.host) {
    case homeWidgetToggleRecordingHost:
      // The app normally does this when it starts, so a recording that is still running shows its time of today
      await db.recordingDao.splitOpenRecordingsSpanningMidnight(current);
      await _toggleRecording(db, uri.queryParameters['project'], current);
      return true;
    case homeWidgetToggleTaskHost:
      final syncIdHash = uri.queryParameters['task'];
      if (syncIdHash != null) {
        await _toggleTask(db, syncIdHash);
      }
      return true;
  }
  return false;
}

Future<void> _toggleRecording(AppDatabase db, String? projectHashId, DateTime now) async {
  final ownUserId = (await db.syncStates.getSyncState())?.userId;
  final recordingJoin = await db.recordingDao.selectActiveRecording(now, ownUserId).getSingleOrNull();

  if (recordingJoin != null) {
    final recording = recordingJoin.readTable(db.recordings);
    final team = await db.teamStates.getTeamState();
    if (team.canEdit(ownUserId: ownUserId, table: recordingsTable, isTeam: recording.isTeam, userId: recording.userId)) {
      await db.recordingDao.stopRecording(recording, now);
    }
    return;
  }

  final today = normalizeDate(now);
  final activeBlock = findActiveTimeblock(
    filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(today).get(), today),
    now,
  );
  final project = await db.projectDao.getProjectBySyncIdHash(projectHashId ??
      activeBlock?.projectHashId ??
      await db.settingsDao.loadString(SettingsKey.lastRecordingProject) ??
      '');
  if (project == null || !await db.projectDao.canCreateIn(project.syncIdHash, recordingsTable)) {
    return;
  }

  await db.recordingDao.startRecording(
    projectHashId: project.syncIdHash,
    // The description of the timeblock only fits if the recording is for its project
    description: activeBlock?.projectHashId == project.syncIdHash ? _nullIfEmpty(activeBlock?.description) : null,
    paymentType: project.defaultPaymentType,
    payment: project.defaultPayment,
    now: now,
  );
}

Future<void> _toggleTask(AppDatabase db, String syncIdHash) async {
  final task = await db.taskDao.getEntryBySyncIdHash(syncIdHash);
  if (task == null) return;
  final ownUserId = (await db.syncStates.getSyncState())?.userId;
  final team = await db.teamStates.getTeamState();
  if (team.canEdit(ownUserId: ownUserId, table: tasksTable, isTeam: task.isTeam, userId: task.userId)) {
    await db.taskDao.setTaskDone(task, !task.isDone);
  }
}
