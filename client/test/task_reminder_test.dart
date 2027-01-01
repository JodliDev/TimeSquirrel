import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/floating_notification/mobile/ios_floating_notification.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations_en.dart';
import 'package:time_squirrel_client/task_reminders/reminder_permission.dart';
import 'package:time_squirrel_client/task_reminders/task_reminders.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;
  /// How often the notification permission was requested
  var permissionRequests = 0;

  final now = DateTime(2026, 12, 13, 10);

  setUp(() async {
    permissionRequests = 0;
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<Task> taskTitled(String title) async => (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);

  Future<void> pumpList(WidgetTester tester, {String? project, bool premium = true}) async {
    setScreenSize(tester, const Size(600, 1000));
    await pumpScreen(
      tester,
      Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: project ?? projectHashId))),
      db: db,
      premium: premium,
      overrides: [taskReminderPermissionProvider.overrideWithValue(() async => permissionRequests++)],
    );
  }

  group('Upcoming reminders', () {
    test('Only open tasks that are not team tasks with a reminder in the future, the earliest first', () async {
      await db.taskDao.addTask(title: 'Later', reminderDate: DateTime(2026, 12, 20, 9), projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'Sooner', reminderDate: DateTime(2026, 12, 14, 9), projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'Past', reminderDate: DateTime(2026, 12, 13, 9), projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'Done', reminderDate: DateTime(2026, 12, 15, 9), projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'No reminder', projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'Team', reminderDate: DateTime(2026, 12, 15, 9), projectHashId: projectHashId);
      await db.taskDao.setTaskDone(await taskTitled('Done'), true);
      await db.customStatement("UPDATE tasks SET is_team = 1 WHERE title = 'Team'");

      final reminders = await listUpcomingTaskReminders(db, now);
      expect([for (final reminder in reminders) reminder.title], ['Sooner', 'Later']);
      expect(reminders.first.time, DateTime(2026, 12, 14, 9));
      expect(reminders.first.project?.name, 'Work');
      expect([for (final reminder in await listUpcomingTaskReminders(db, now, limit: 1)) reminder.title], ['Sooner']);
    });

    test('The key identifies the task and changes with the content of the notification', () async {
      await db.taskDao.addTask(title: 'Task', reminderDate: DateTime(2026, 12, 14, 9), projectHashId: projectHashId);
      final task = await taskTitled('Task');
      final reminder = (await listUpcomingTaskReminders(db, now)).single;

      expect(isTaskReminderKey(reminder.key), isTrue);
      expect(isTaskReminderKey('1765612800000|project|1|2'), isFalse);
      expect(taskSyncIdHashOfReminderKey(reminder.key), task.syncIdHash);
      expect(reminder.body(AppLocalizationsEn()), 'Work');

      await db.taskDao.updateTask(task.copyWith(title: 'Renamed', dueDate: Value(DateTime(2026, 12, 15))));
      final changed = (await listUpcomingTaskReminders(db, now)).single;
      expect(changed.key, isNot(reminder.key));
      expect(changed.body(AppLocalizationsEn()), 'Work · Due Dec 15, 2026');
    });

    test('Due reminders are kept until their task is done or deleted, or their reminder changes', () async {
      final due = DateTime(2026, 12, 14, 9);
      for (final title in ['Open', 'Renamed', 'Done', 'Deleted', 'Moved']) {
        await db.taskDao.addTask(title: title, reminderDate: due, projectHashId: projectHashId);
      }
      final keys = {for (final reminder in await listUpcomingTaskReminders(db, now)) reminder.title: reminder.key};
      final scheduled = [...keys.values, '1765612800000|project|1|2'];
      // Not due yet, so they are in the list of upcoming reminders instead
      expect(await listDueTaskReminderKeys(db, now, scheduled), isEmpty);

      await db.taskDao.updateTask((await taskTitled('Renamed')).copyWith(title: 'New title'));
      await db.taskDao.setTaskDone(await taskTitled('Done'), true);
      await db.taskDao.deleteEntry((await taskTitled('Deleted')).id);
      await db.taskDao.updateTask((await taskTitled('Moved')).copyWith(reminderDate: Value(DateTime(2026, 12, 20, 9))));

      expect(await listDueTaskReminderKeys(db, due, scheduled), unorderedEquals([keys['Open'], keys['Renamed']]));
    });

    test('The button of the notification marks the task as done', () async {
      await db.taskDao.addTask(title: 'Task', reminderDate: DateTime(2026, 12, 14, 9), projectHashId: projectHashId);
      final reminder = (await listUpcomingTaskReminders(db, now)).single;

      await markTaskDoneFromReminder(db, reminder.key);
      final task = await taskTitled('Task');
      expect(task.isDone, isTrue);
      expect(task.needsUpload, isTrue);
      expect(await listUpcomingTaskReminders(db, now), isEmpty);
    });

    test('Reminders are stored and synced as milliseconds since epoch', () async {
      await db.taskDao.addTask(title: 'Task', reminderDate: DateTime(2026, 12, 14, 9), projectHashId: projectHashId);
      final json = await db.taskDao.mapToJson(await taskTitled('Task'));
      expect(json['reminderDate'], DateTime(2026, 12, 14, 9).millisecondsSinceEpoch);
      expect((await db.taskDao.getFromJson(json)).reminderDate, DateTime(2026, 12, 14, 9));
    });
  });

  group('iOS limit of scheduled notifications', () {
    IosScheduledNotification notification(String key, DateTime time, {bool isReminder = true}) =>
        IosScheduledNotification(time: time, key: key, title: key, body: null, isReminder: isReminder);
    IosScheduledNotification openApp(DateTime time) => notification('open app', time);
    List<String> keys(List<IosScheduledNotification> list) => [for (final n in list) n.key];

    test('Schedules everything, sorted by time, if it fits', () {
      final selected = selectIosScheduledNotifications(
        [notification('reminder', DateTime(2026, 12, 15)), notification('timeblock', DateTime(2026, 12, 14))],
        max: 3,
        openApp: openApp,
      );
      expect(keys(selected), ['timeblock', 'reminder']);
    });

    test('Schedules the soonest of both kinds, and asks to open the app after the last one', () {
      final candidates = [
        for (var day = 1; day <= 5; day++) notification('timeblock $day', DateTime(2027, 1, day, 9)),
        notification('reminder 2', DateTime(2027, 1, 2, 8)),
        notification('reminder 9', DateTime(2027, 1, 9, 8)),
      ];
      final selected = selectIosScheduledNotifications(candidates, max: 4, openApp: openApp);
      expect(keys(selected), ['timeblock 1', 'reminder 2', 'timeblock 2', 'open app']);
      expect(selected.last.time, DateTime(2027, 1, 2, 9, 1));
    });

    List<IosScheduledNotification> floating(int count) => [
      for (var day = 1; day <= count; day++) notification('floating $day', DateTime(2027, 1, day, 9), isReminder: false),
    ];

    test('Floating notifications do not take the places of later reminders', () {
      final selected = selectIosScheduledNotifications(
        [...floating(10), notification('reminder 20', DateTime(2027, 1, 20)), notification('reminder 21', DateTime(2027, 1, 21))],
        max: 6,
        openApp: openApp,
      );
      // The app has to be opened before the first floating notification that is missing
      expect(keys(selected), ['floating 1', 'floating 2', 'floating 3', 'open app', 'reminder 20', 'reminder 21']);
    });

    test('Never schedules more than the limit', () {
      for (var floatingCount = 0; floatingCount <= 12; floatingCount++) {
        for (var reminderCount = 0; reminderCount <= 12; reminderCount++) {
          final selected = selectIosScheduledNotifications(
            [...floating(floatingCount), for (var day = 1; day <= reminderCount; day++) notification('reminder $day', DateTime(2027, 1, day, 8))],
            max: 7,
            openApp: openApp,
          );
          final total = floatingCount + reminderCount;
          expect(selected, hasLength(total < 7 ? total : 7), reason: '$floatingCount floating, $reminderCount reminders');
          expect(keys(selected).contains('open app'), total > 7);
        }
      }
    });
  });

  group('Task dialog', () {
    Future<void> enterNewTask(WidgetTester tester) async {
      await openNewTaskDialog(tester);
      await tester.enterText(find.byType(TextFormField).first, 'New');
    }

    testScreen('Sets and removes a reminder', at: now, (tester) async {
      await pumpList(tester);
      await enterNewTask(tester);
      await tester.tap(find.text('Reminder'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('20'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      // The time picker starts at the next full hour
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Sun, Dec 20, 2026 11:00'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect((await taskTitled('New')).reminderDate, DateTime(2026, 12, 20, 11));
      expect(permissionRequests, 1);
      expect(find.byIcon(Icons.notifications_outlined), findsOneWidget);
      expect(find.text('Dec 20, 2026 11:00'), findsOneWidget);

      await openTaskDialog(tester, 'New');
      await tester.tap(find.byTooltip('Remove reminder'));
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect((await taskTitled('New')).reminderDate, isNull);
      expect(permissionRequests, 1);
      expect(find.byIcon(Icons.notifications_outlined), findsNothing);
    });

    testScreen('Is a pro feature', at: now, (tester) async {
      await pumpList(tester, premium: false);
      await enterNewTask(tester);
      await tester.tap(find.text('Reminder'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsNothing);
    });

    testScreen('Is hidden for team tasks', at: now, (tester) async {
      await db.syncStates.saveConnection(url: 'http://server', userId: 1, token: 'token');
      await db.teamStates.saveTeam(teamId: 7, permissions: const TeamPermissions(readTasks: true, writeTasks: true, createTasks: true));
      await db.customStatement('UPDATE projects SET is_team = 1 WHERE sync_id_hash = ?', [projectHashId]);
      await db.taskDao.addTask(title: 'Team task', reminderDate: DateTime(2026, 12, 20, 9), projectHashId: projectHashId);
      await pumpList(tester);
      // Not even an existing reminder (e.g. set via CalDav) is shown
      expect(find.byIcon(Icons.notifications_outlined), findsNothing);

      await openTaskDialog(tester, 'Team task');
      expect(find.text('Reminder'), findsNothing);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await enterNewTask(tester);
      expect(find.text('Reminder'), findsNothing);
    });
  });
}
