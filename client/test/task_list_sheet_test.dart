import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';
import 'package:time_squirrel_client/widgets/task_list_sheet.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  testScreen('Can add, check and delete Task entries in the TaskListSheet', (tester) async {
    final db = createTestDatabase();
    final project = (await db.projectDao.getProjectById(
      await db.projectDao.addProject(name: 'Work', color: Colors.teal),
    ))!;
    Future<List<Task>> getTasks() async =>
        (await db.taskDao.getAllTasks()).where((task) => task.projectHashId == project.syncIdHash).toList();

    await pumpScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => TaskListSheet.show(context, project: project, day: DateTime(2026, 10, 24, 10)),
            child: const Text('Open'),
          ),
        ),
      ),
      db: db,
    );
    expect(find.byType(TaskList), findsNothing);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskList), findsOneWidget);
    expect(find.text('Work'), findsOneWidget);

    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Write report');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect((await getTasks()).single.title, 'Write report');
    expect(find.text('Write report'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    expect((await getTasks()).single.isDone, isTrue);
    expect(find.byIcon(Icons.check_box), findsOneWidget);

    expect(find.byIcon(Icons.delete_outline), findsNothing);
    await tester.tap(find.text('Write report'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(await getTasks(), isEmpty);
    expect(find.byType(TaskDialog), findsNothing);
    expect(find.text('Write report'), findsNothing);
  });
}
