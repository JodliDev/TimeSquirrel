import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';
import 'package:time_squirrel_client/widgets/task_tags_field.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  /// Tags are a pro feature, so they can only be edited if [premium] is set
  Future<void> pumpList(WidgetTester tester, {bool premium = false}) async {
    setScreenSize(tester, const Size(600, 1000));
    await pumpScreen(
      tester,
      Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))),
      db: db,
      premium: premium,
    );
  }

  Future<Task> taskTitled(String title) async => (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);

  /// Vertical position of the first widget with [text]
  double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

  group('TaskTagsField.addTag', () {
    test('trims, ignores empty and duplicate tags and uses the spelling of known tags', () {
      expect(TaskTagsField.addTag([], '  Work ', []), ['Work']);
      expect(TaskTagsField.addTag(['Work'], ' ', []), ['Work']);
      expect(TaskTagsField.addTag(['Work'], 'work', []), ['Work']);
      expect(TaskTagsField.addTag(['Work'], 'home', ['Home']), ['Work', 'Home']);
    });
  });

  test('Tags are stored and synced as a list, tasks without tags in the payload have none', () async {
    await db.taskDao.addTask(title: 'Tagged', tags: ['Work', 'Urgent'], projectHashId: projectHashId);
    final task = await taskTitled('Tagged');
    expect(task.tags, ['Work', 'Urgent']);

    final json = await db.taskDao.mapToJson(task);
    expect(json['tags'], ['Work', 'Urgent']);
    expect((await db.taskDao.getFromJson(json)).tags, ['Work', 'Urgent']);
  });

  testScreen('Groups tasks by tag, shows tasks with several tags in each group and collapses groups', (tester) async {
    await db.taskDao.addTask(title: 'Untagged', projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Both', tags: ['work', 'Home'], projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Only work', tags: ['work'], projectHashId: projectHashId);
    await pumpList(tester);

    // Untagged tasks first, then the groups sorted alphabetically ignoring case
    expect(find.text('Both'), findsNWidgets(2));
    expect(topOf(tester, 'Untagged'), lessThan(topOf(tester, 'Home')));
    expect(topOf(tester, 'Home'), lessThan(topOf(tester, 'work')));
    expect(topOf(tester, 'work'), lessThan(topOf(tester, 'Only work')));
    expect(find.text('0 / 2'), findsOneWidget);
    expect(find.text('0 / 1'), findsOneWidget);

    await tester.tap(find.text('work'));
    await tester.pumpAndSettle();
    expect(find.text('Only work'), findsNothing);
    expect(find.text('Both'), findsOneWidget);
    expect(find.text('0 / 2'), findsOneWidget);

    await tester.tap(find.text('work'));
    await tester.pumpAndSettle();
    expect(find.text('Only work'), findsOneWidget);
    expect(find.text('Both'), findsNWidgets(2));
  });

  testScreen('Shows done tasks after the open ones, also within groups', (tester) async {
    await db.taskDao.addTask(title: 'Done', projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Open', projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Done tagged', tags: ['Work'], projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Open tagged', tags: ['Work'], projectHashId: projectHashId);
    await db.taskDao.setTaskDone(await taskTitled('Done'), true);
    await db.taskDao.setTaskDone(await taskTitled('Done tagged'), true);
    await pumpList(tester);

    expect(topOf(tester, 'Open'), lessThan(topOf(tester, 'Done')));
    expect(topOf(tester, 'Done'), lessThan(topOf(tester, 'Work')));
    expect(topOf(tester, 'Open tagged'), lessThan(topOf(tester, 'Done tagged')));

    // Checking a task moves it to the end
    await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
    await tester.pumpAndSettle();
    expect(topOf(tester, 'Done'), lessThan(topOf(tester, 'Open')));
    expect(topOf(tester, 'Open'), lessThan(topOf(tester, 'Work')));
  });

  testScreen('Adds tags in the task dialog with suggestions of the project', (tester) async {
    await db.taskDao.addTask(title: 'Existing', tags: ['Home'], projectHashId: projectHashId);
    await pumpList(tester, premium: true);

    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'New task');
    final tagField = find.widgetWithText(TextField, 'Tags');

    // Typed tag, added with Enter
    await tester.enterText(tagField, 'Urgent');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Urgent'), findsOneWidget);

    // Suggestion of the project
    await tester.enterText(tagField, 'ho');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Home'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Home'), findsOneWidget);

    // Removed again and added on saving, since it was typed but not added yet
    await tester.tap(find.descendant(of: find.widgetWithText(InputChip, 'Urgent'), matching: find.byTooltip('Remove tag')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Urgent'), findsNothing);
    await tester.enterText(tagField, 'Later');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect((await taskTitled('New task')).tags, ['Home', 'Later']);
    expect(find.text('New task'), findsNWidgets(2));
  });
}
