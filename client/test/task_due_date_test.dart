import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  final today = DateTime(2026, 12, 13);

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<Task> taskTitled(String title) async => (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);

  Future<void> pumpList(WidgetTester tester) async {
    setScreenSize(tester, const Size(600, 1000));
    await pumpScreen(tester, Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))), db: db);
  }

  Text textOf(WidgetTester tester, String text) => tester.widget<Text>(find.text(text));

  test('The due date is stored and synced as YYYY-MM-DD', () async {
    await db.taskDao.addTask(title: 'Task', dueDate: DateTime(2026, 12, 20), projectHashId: projectHashId);
    final task = await taskTitled('Task');
    expect(task.dueDate, DateTime(2026, 12, 20));

    final json = await db.taskDao.mapToJson(task);
    expect(json['dueDate'], '2026-12-20');
    expect((await db.taskDao.getFromJson(json)).dueDate, DateTime(2026, 12, 20));

    await db.taskDao.updateTask(task.copyWith(dueDate: const Value(null)));
    expect((await taskTitled('Task')).dueDate, isNull);
  });

  testScreen('Shows the due date below the title, in red if an open task is overdue', at: today, (tester) async {
    await db.taskDao.addTask(title: 'Later', dueDate: DateTime(2026, 12, 20), projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Today', dueDate: today, projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Overdue', dueDate: DateTime(2026, 12, 10), projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Done', dueDate: DateTime(2026, 12, 11), projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'No due date', projectHashId: projectHashId);
    await db.taskDao.setTaskDone(await taskTitled('Done'), true);
    await pumpList(tester);

    final errorColor = Theme.of(tester.element(find.byType(TaskList))).colorScheme.error;
    expect(find.text('Due Dec 20, 2026'), findsOneWidget);
    expect(find.text('Due Dec 13, 2026'), findsOneWidget);
    expect(textOf(tester, 'Due Dec 13, 2026').style?.color, isNot(errorColor));
    expect(textOf(tester, 'Was due Dec 10, 2026').style?.color, errorColor);
    // Done tasks are not overdue
    expect(textOf(tester, 'Due Dec 11, 2026').style?.color, isNot(errorColor));
    expect(find.textContaining('Due'), findsNWidgets(3));
  });

  testScreen('Sets and removes the due date in the task dialog, not before the begin date', at: today, (tester) async {
    await db.taskDao.addTask(title: 'Task', beginDate: DateTime(2026, 12, 15), projectHashId: projectHashId);
    await pumpList(tester);

    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    expect(find.text('Begins Tue, Dec 15, 2026'), findsOneWidget);

    // Days before the begin date cannot be selected: the picker starts at the begin date and stays there
    await tester.tap(find.text('Due date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('14'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Due Tue, Dec 15, 2026'), findsOneWidget);

    await tester.tap(find.text('Due Tue, Dec 15, 2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Due Sun, Dec 20, 2026'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await taskTitled('Task')).dueDate, DateTime(2026, 12, 20));
    expect(find.text('Due Dec 20, 2026'), findsOneWidget);

    await tester.tap(find.text('Task'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove due date'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await taskTitled('Task')).dueDate, isNull);
  });
}
