import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/task/task_filter.dart';
import 'package:time_squirrel_client/screens/tasks_screen.dart';
import 'package:time_squirrel_client/services/sync_service.dart';

import 'helpers/fake_server.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String acorns;
  late String berries;

  setUp(() async {
    db = createTestDatabase();
    // Added in reverse order, so the projects have to be sorted by name
    berries = await addTestProject(db, name: 'Berries', color: Colors.red);
    acorns = await addTestProject(db, name: 'acorns', color: Colors.brown);
    await db.taskDao.addTask(title: 'Collect acorns', projectHashId: acorns);
    await db.taskDao.addTask(title: 'Bury them', description: 'Somewhere SAFE', projectHashId: acorns);
    await db.taskDao.addTask(title: 'Pick berries', projectHashId: berries, tags: ['Summer']);
    final done = (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == 'Pick berries');
    await db.taskDao.setTaskDone(done, true);
  });

  Future<void> pumpTasksScreen(WidgetTester tester, {SyncService? syncService}) async {
    setScreenSize(tester, const Size(1000, 1200));
    await pumpScreen(tester, const TasksScreen(), db: db, syncService: syncService);
  }

  double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

  Future<void> search(WidgetTester tester, String text) async {
    await tester.enterText(find.widgetWithText(TextField, 'Search tasks'), text);
    await tester.pumpAndSettle();
  }

  group('TaskFilter', () {
    final task = Task.fromJson({
      'id': 1,
      'syncIdHash': 'task',
      'title': 'Collect Acorns',
      'description': 'In the park',
      'isDone': false,
      'projectId': 'project',
      'priority': 0,
      'sortOrder': 0,
      'tags': <String>[],
      'lastChange': DateTime(2026).toIso8601String(),
      'needsUpload': false,
      'isTeam': true,
      'assignedTo': 2,
    });

    test('searches the title and the description for the text, ignoring the case', () {
      expect(const TaskFilter(search: 'acorn').matches(task), isTrue);
      expect(const TaskFilter(search: ' LECT ').matches(task), isTrue);
      expect(const TaskFilter(search: 'park').matches(task), isTrue);
      expect(const TaskFilter(search: 'berries').matches(task), isFalse);
    });

    test('filters by done state and assignment', () {
      expect(const TaskFilter(status: TaskStatusFilter.open).matches(task), isTrue);
      expect(const TaskFilter(status: TaskStatusFilter.completed).matches(task), isFalse);
      expect(const TaskFilter(assignedTo: 2).matches(task), isTrue);
      expect(const TaskFilter(assignedTo: 1).matches(task), isFalse);
    });
  });

  testScreen('shows all tasks grouped by project, sorted by name', (tester) async {
    await pumpTasksScreen(tester);

    expect(topOf(tester, 'acorns'), lessThan(topOf(tester, 'Collect acorns')));
    expect(topOf(tester, 'Collect acorns'), lessThan(topOf(tester, 'Bury them')));
    expect(topOf(tester, 'Bury them'), lessThan(topOf(tester, 'Berries')));
    expect(topOf(tester, 'Berries'), lessThan(topOf(tester, 'Pick berries')));
    // The task lists group by tag and have no buttons, since the done tasks are filtered by the screen
    expect(find.text('Summer'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Remove all done tasks'), findsNothing);
    // One for the untagged tasks of each project and one for the tag
    expect(findNewTaskLine(), findsNWidgets(3));
    // Done tasks of the project headers (the tag header shows the same for Berries)
    expect(find.text('0 / 2'), findsOneWidget);
    expect(find.text('1 / 1'), findsNWidgets(2));
  });

  testScreen('projects without tasks are not shown', (tester) async {
    await addTestProject(db, name: 'Empty');
    await pumpTasksScreen(tester);

    expect(find.text('acorns'), findsOneWidget);
    expect(find.text('Empty'), findsNothing);
  });

  testScreen('shows a message if there are no tasks', (tester) async {
    for (final task in await db.taskDao.getAllTasks()) {
      await db.taskDao.deleteEntry(task.id);
    }
    await pumpTasksScreen(tester);

    expect(find.text('No tasks'), findsOneWidget);
    expect(find.text('acorns'), findsNothing);
  });

  testScreen('project groups can be collapsed', (tester) async {
    await pumpTasksScreen(tester);

    await tester.tap(find.text('acorns'));
    await tester.pumpAndSettle();
    expect(find.text('Collect acorns'), findsNothing);
    expect(find.text('Pick berries'), findsOneWidget);

    await tester.tap(find.text('acorns'));
    await tester.pumpAndSettle();
    expect(find.text('Collect acorns'), findsOneWidget);
  });

  testScreen('filters while typing and hides projects without matching tasks', (tester) async {
    await pumpTasksScreen(tester);

    await search(tester, 'safe');
    expect(find.text('Bury them'), findsOneWidget);
    expect(find.text('Collect acorns'), findsNothing);
    expect(find.text('Berries'), findsNothing);
    // New tasks might not match the filter
    expect(findNewTaskLine(), findsNothing);

    await search(tester, 'BERR');
    expect(find.text('Pick berries'), findsOneWidget);
    expect(find.text('acorns'), findsNothing);

    await search(tester, 'nothing like this');
    expect(find.text('No matching tasks'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();
    expect(find.text('Collect acorns'), findsOneWidget);
    expect(find.text('Pick berries'), findsOneWidget);
  });

  /// Opens the menu of the filter chip that shows [chipLabel] and selects [option]
  Future<void> selectFilter(WidgetTester tester, String chipLabel, String option) async {
    await tester.tap(find.widgetWithText(FilterChip, chipLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, option));
    await tester.pumpAndSettle();
  }

  testScreen('filters open and completed tasks', (tester) async {
    await pumpTasksScreen(tester);

    await selectFilter(tester, 'All tasks', 'Open');
    expect(find.widgetWithText(FilterChip, 'Open'), findsOneWidget);
    expect(find.text('Collect acorns'), findsOneWidget);
    expect(find.text('Pick berries'), findsNothing);

    await selectFilter(tester, 'Open', 'Completed');
    expect(find.text('Collect acorns'), findsNothing);
    expect(find.text('Pick berries'), findsOneWidget);

    await selectFilter(tester, 'Completed', 'All tasks');
    expect(find.text('Collect acorns'), findsOneWidget);
    expect(find.text('Pick berries'), findsOneWidget);
  });

  testScreen('the filters fit on small screens', (tester) async {
    setScreenSize(tester, const Size(320, 640));
    await pumpScreen(tester, const TasksScreen(), db: db);

    // Below the search field
    expect(topOf(tester, 'All tasks'), greaterThan(tester.getBottomLeft(find.byType(SearchBar)).dy));
    expect(tester.takeException(), isNull);
  });

  testScreen('the assignment filter is only offered in a team', (tester) async {
    await pumpTasksScreen(tester);

    expect(find.text('Assigned to'), findsNothing);
  });

  testScreen('filters the tasks assigned to a team member, the user is the first option', (tester) async {
    final server = FakeServer((request) => switch (request.path) {
          '/api/team/getInfo' => {
              'teamLabel': 'Squirrels',
              'users': [
                {'userId': 2, 'userLabel': 'Alice'},
                {'userId': 1, 'userLabel': 'Bob'},
              ],
            },
          _ => null,
        });
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');
    await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(isAdmin: true));
    final team = await addTestProject(db, name: 'Team', isTeam: true);
    await db.taskDao.addTask(title: 'For Alice', projectHashId: team);
    await db.taskDao.addTask(title: 'For Bob', projectHashId: team);
    for (final task in await db.taskDao.getAllTasks()) {
      if (task.title == 'For Alice') await db.taskDao.assignTask(task, 2);
      if (task.title == 'For Bob') await db.taskDao.assignTask(task, 1);
    }
    await pumpTasksScreen(tester, syncService: createTestSyncService(db, server));

    await tester.tap(find.widgetWithText(FilterChip, 'Assigned to'));
    await tester.pumpAndSettle();
    expect(topOf(tester, 'Anyone'), lessThan(topOf(tester, 'Bob (you)')));
    expect(topOf(tester, 'Bob (you)'), lessThan(topOf(tester, 'Alice')));
    await tester.tap(find.widgetWithText(MenuItemButton, 'Alice'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Alice'), findsOneWidget);

    expect(find.text('For Alice'), findsOneWidget);
    expect(find.text('For Bob'), findsNothing);
    expect(find.text('Collect acorns'), findsNothing);
  });
}
