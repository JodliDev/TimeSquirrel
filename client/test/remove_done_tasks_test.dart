import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/tasks_provider.dart';
import 'package:time_squirrel_client/screens/settings_screen.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  final now = DateTime(2026, 12, 13, 12);
  const day = Duration.secondsPerDay;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<List<String>> titles() async => [for (final task in await db.taskDao.getAllTasks()) task.title];

  /// Adds a task that was completed [daysAgo] days before [now] (open if null)
  Future<void> addTask(String title, {int? daysAgo}) async {
    await db.taskDao.addTask(title: title, projectHashId: projectHashId);
    if (daysAgo != null) {
      final task = (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);
      await withClock(Clock.fixed(now.subtract(Duration(days: daysAgo))), () => db.taskDao.setTaskDone(task, true));
    }
  }

  /// Runs what the app does when it starts (at [now])
  Future<void> start() async {
    final container = ProviderContainer(overrides: [AppDatabase.provider.overrideWith((ref) => db)]);
    addTearDown(container.dispose);
    await withClock(Clock.fixed(now), () => container.read(removeDoneTasksOnStartProvider.future));
  }

  Future<int> savedSeconds() async => (await db.settingsDao.loadInt(SettingsKey.removeDoneTasksAfter))!;

  test('Deletes all done tasks on start by default, and syncs the deletions', () async {
    await addTask('Open');
    await addTask('Done', daysAgo: 0);
    final doneHash = (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == 'Done').syncIdHash;

    await start();

    expect(await titles(), ['Open']);
    final deletion = (await db.deletionDao.getAllDeletions()).single;
    expect(deletion.table, tasksTable);
    expect(deletion.syncIdHash, doneHash);
  });

  test('Only deletes tasks that were completed longer ago than the timeframe', () async {
    await addTask('Open');
    await addTask('Done today', daysAgo: 0);
    await addTask('Done 6 days ago', daysAgo: 6);
    await addTask('Done 7 days ago', daysAgo: 7);
    await addTask('Done 40 days ago', daysAgo: 40);
    await db.settingsDao.saveInt(SettingsKey.removeDoneTasksAfter, 7 * day);

    await start();

    expect(await titles(), ['Open', 'Done today', 'Done 6 days ago']);
  });

  test('Uses the last change of done tasks without complete date', () async {
    await addTask('Old', daysAgo: 0);
    await addTask('Recent', daysAgo: 0);
    final old = DateTime(2026, 10, 1).millisecondsSinceEpoch ~/ 1000;
    await db.customStatement("UPDATE tasks SET complete_date = NULL WHERE title IN ('Old', 'Recent')");
    await db.customStatement("UPDATE tasks SET last_change = ? WHERE title = 'Old'", [old]);
    await db.settingsDao.saveInt(SettingsKey.removeDoneTasksAfter, 30 * day);

    await start();

    expect(await titles(), ['Recent']);
  });

  test('Keeps the done tasks if set to never, also if it was switched off before it had timeframes', () async {
    await addTask('Open');
    await addTask('Done', daysAgo: 400);
    await db.settingsDao.saveInt(SettingsKey.removeDoneTasksAfter, removeDoneTasksNever);
    await start();
    expect(await titles(), ['Open', 'Done']);

    await db.settingsDao.saveBool(SettingsKey.removeDoneTasksAfter, false);
    await start();
    expect(await titles(), ['Open', 'Done']);
    expect(await db.deletionDao.getAllDeletions(), isEmpty);

    // Switched on means immediately
    await db.settingsDao.saveBool(SettingsKey.removeDoneTasksAfter, true);
    await start();
    expect(await titles(), ['Open']);
  });

  test('Keeps done tasks of team members that cannot be deleted', () async {
    await db.syncStates.saveConnection(url: 'http://server', userId: 1, userToken: 'user', token: 'token');
    await db.teamStates.saveTeamToken('teamToken');
    await db.teamStates.saveTeam(teamId: 7, permissions: const TeamPermissions(readTasks: true));
    await addTask('Own', daysAgo: 1);
    await addTask('Own team task', daysAgo: 1);
    await addTask('Of another member', daysAgo: 1);
    await db.customStatement("UPDATE tasks SET is_team = 1, user_id = 1 WHERE title = 'Own team task'");
    await db.customStatement("UPDATE tasks SET is_team = 1, user_id = 2 WHERE title = 'Of another member'");

    expect(await db.taskDao.deleteDoneTasks(completedBefore: now), 2);
    expect(await titles(), ['Of another member']);

    // With the permission to change tasks of others, it is deleted as well
    await db.teamStates.savePermissions(const TeamPermissions(readTasks: true, writeTasks: true));
    expect(await db.taskDao.deleteDoneTasks(completedBefore: now), 1);
    expect(await titles(), isEmpty);
  });

  group('Settings', () {
    Future<Finder> pumpSettings(WidgetTester tester) async {
      await pumpScreen(tester, const SettingsScreen(), db: db, syncService: createTestSyncService(db));
      final field = find.widgetWithText(DropdownButtonFormField<int>, 'Remove completed tasks');
      await tester.scrollUntilVisible(field, 100, scrollable: find.byType(Scrollable).first);
      return field;
    }

    Future<void> select(WidgetTester tester, Finder field, String option) async {
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }

    testScreen('The timeframe can be chosen in the general settings and is saved in seconds', (tester) async {
      final field = await pumpSettings(tester);
      expect(find.descendant(of: field, matching: find.text('Immediately')), findsOneWidget);

      await select(tester, field, 'After a month');
      expect(await savedSeconds(), 30 * day);
      await select(tester, field, 'After a week');
      expect(await savedSeconds(), 7 * day);
      await select(tester, field, 'After 6 months');
      expect(await savedSeconds(), 180 * day);
      await select(tester, field, 'After a year');
      expect(await savedSeconds(), 365 * day);
      await select(tester, field, 'Never');
      expect(await savedSeconds(), removeDoneTasksNever);
      await select(tester, field, 'Immediately');
      expect(await savedSeconds(), 0);
    });

    testScreen('Shows a saved timeframe that is not one of the choices', (tester) async {
      await db.settingsDao.saveInt(SettingsKey.removeDoneTasksAfter, 3 * day);
      final field = await pumpSettings(tester);
      expect(find.descendant(of: field, matching: find.text('After 3 days')), findsOneWidget);
    });
  });
}
