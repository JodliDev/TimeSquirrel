import 'package:clock/clock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/task/task_sort_order.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  // Not via a stream query, which does not emit while a widget test runs
  Future<List<Task>> projectTasks() async =>
      (await db.taskDao.getAllTasks()).where((task) => task.projectHashId == projectHashId).toList();
  Future<List<String>> titles() async => [for (final task in await projectTasks()) task.title];
  Future<Task> taskTitled(String title) async => (await projectTasks()).singleWhere((task) => task.title == title);

  /// Adds tasks with [titles] and the sort orders [orders]
  Future<void> addTasks(List<String> titles, List<int> orders) async {
    for (final (index, title) in titles.indexed) {
      await db.taskDao.addTask(title: title, projectHashId: projectHashId);
      await db.taskDao.updateTask((await taskTitled(title)).copyWith(sortOrder: orders[index]), true);
    }
  }

  /// Sort orders of the tasks that [moveTaskSortOrders] changes, by title
  Future<Map<String, int>> move(String title, {String? after, String? before}) async {
    final changed = moveTaskSortOrders(
      await projectTasks(),
      await taskTitled(title),
      after: after == null ? null : await taskTitled(after),
      before: before == null ? null : await taskTitled(before),
    );
    return {for (final task in changed) task.title: task.sortOrder};
  }

  test('New tasks get the seconds since 2001 as sort order, like Apple Reminders', () async {
    expect(newTaskSortOrder(DateTime.utc(2001)), 0);
    expect(newTaskSortOrder(DateTime.utc(2026, 11, 1, 0, 0, 1, 999)), DateTime.utc(2026, 11, 1).difference(DateTime.utc(2001)).inSeconds + 1);

    await withClock(Clock.fixed(DateTime.utc(2026, 11, 2)), () => db.taskDao.addTask(title: 'Later', projectHashId: projectHashId));
    await withClock(Clock.fixed(DateTime.utc(2026, 11, 1)), () => db.taskDao.addTask(title: 'Earlier', projectHashId: projectHashId));
    expect((await taskTitled('Earlier')).sortOrder, newTaskSortOrder(DateTime.utc(2026, 11, 1)));
    expect(await titles(), ['Earlier', 'Later']);

    // Synced as a number
    final json = await db.taskDao.mapToJson(await taskTitled('Earlier'));
    expect(json['sortOrder'], newTaskSortOrder(DateTime.utc(2026, 11, 1)));
  });

  test('Tasks are sorted by sort order, ties by creation', () async {
    await addTasks(['A', 'B', 'C', 'D'], [5, 0, 5, -1]);
    expect(await titles(), ['D', 'B', 'A', 'C']);
    expect([for (final task in await db.taskDao.getAllTasks()) task.title], ['D', 'B', 'A', 'C']);
  });

  test('A moved task gets a sort order between its neighbors', () async {
    await addTasks(['A', 'B', 'C', 'D'], [0, 100, 200, 300]);
    expect(await move('D', after: 'A'), {'D': 50});
    expect(await move('A', before: 'D'), {'A': 250});
    expect(await move('D', before: 'A'), {'D': 0 - 1024});
    expect(await move('A', after: 'D'), {'A': 300 + 1024});
    expect(await move('B', after: 'A'), isEmpty);
  });

  test('Tasks after a moved task are pushed back if there is no space', () async {
    await addTasks(['A', 'B', 'C', 'D', 'E'], [10, 11, 12, 12, 100]);
    // Only as many tasks as needed are changed
    expect(await move('E', after: 'A'), {'E': 11, 'B': 12, 'C': 13, 'D': 14});

    // Tasks that all have the same sort order (e.g. created before sort orders existed)
    await db.delete(db.tasks).go();
    await addTasks(['A', 'B', 'C'], [0, 0, 0]);
    expect(await move('C', after: 'A'), {'C': 1, 'B': 2});
  });

  test('TaskDao.moveTask writes the changes unless one of them cannot be edited', () async {
    await addTasks(['A', 'B', 'C'], [0, 1, 2]);
    expect(await db.taskDao.moveTask(await taskTitled('C'), after: await taskTitled('A'), canEdit: (task) async => task.title == 'C'), isEmpty);
    expect(await titles(), ['A', 'B', 'C']);

    final changed = await db.taskDao.moveTask(await taskTitled('C'), after: await taskTitled('A'));
    expect([for (final task in changed) task.title], ['C', 'B']);
    expect(await titles(), ['A', 'C', 'B']);
    expect((await taskTitled('C')).needsUpload, isTrue);
  });

  group('Drag and drop', () {
    Future<void> pumpList(WidgetTester tester) async {
      setScreenSize(tester, const Size(600, 1000));
      await pumpScreen(tester, Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))), db: db);
    }

    /// Drags the task [title] by [offset] with its handle
    Future<void> drag(WidgetTester tester, String title, Offset offset) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.descendant(of: find.widgetWithText(ReorderableDelayedDragStartListener, title), matching: find.byIcon(Icons.drag_indicator))),
      );
      await tester.pump();
      for (var i = 1; i <= 10; i++) {
        await gesture.moveBy(offset / 10);
        await tester.pump(const Duration(milliseconds: 20));
      }
      await gesture.up();
      await tester.pumpAndSettle();
    }

    double rowHeight(WidgetTester tester) => tester.getTopLeft(find.text('B')).dy - tester.getTopLeft(find.text('A')).dy;

    testScreen('Reorders tasks', (tester) async {
      await addTasks(['A', 'B', 'C'], [0, 100, 200]);
      await pumpList(tester);
      final height = rowHeight(tester);

      await drag(tester, 'C', Offset(0, -2 * height));
      expect(await titles(), ['C', 'A', 'B']);
      expect(tester.getTopLeft(find.text('C')).dy, lessThan(tester.getTopLeft(find.text('A')).dy));

      await drag(tester, 'C', Offset(0, height));
      expect(await titles(), ['A', 'C', 'B']);
    });

    testScreen('Keeps done tasks after the open ones and reorders within a tag group', (tester) async {
      await addTasks(['A', 'B', 'Done', 'Tagged 1', 'Tagged 2'], [0, 100, 200, 300, 400]);
      await db.taskDao.setTaskDone(await taskTitled('Done'), true);
      await db.taskDao.updateTask((await taskTitled('Tagged 1')).copyWith(tags: ['Work']));
      await db.taskDao.updateTask((await taskTitled('Tagged 2')).copyWith(tags: ['Work']));
      await pumpList(tester);
      final height = rowHeight(tester);

      // Dropped below the done task, but stays the last open task
      await drag(tester, 'A', Offset(0, 2 * height));
      expect(await titles(), ['B', 'A', 'Done', 'Tagged 1', 'Tagged 2']);

      await drag(tester, 'Tagged 2', Offset(0, -height));
      expect(await titles(), ['B', 'A', 'Done', 'Tagged 2', 'Tagged 1']);
    });
  });
}
