import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  /// Shows a tile of one hour with the size [size]
  Future<void> pumpTile(WidgetTester tester, {required Size size, bool recurring = false, bool interactive = true, String? description}) async {
    final start = DateTime(2026, 10, 24, 10);
    await pumpScreen(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox.fromSize(
            size: size,
            child: EventCardTile(
              startTime: start,
              endTime: start.add(const Duration(hours: 1)),
              title: 'Work',
              color: Colors.teal,
              projectHashId: projectHashId,
              recurring: recurring,
              interactive: interactive,
              description: description,
            ),
          ),
        ),
      ),
      db: db,
    );
  }

  Future<List<Task>> getTasks() async =>
      (await db.taskDao.getAllTasks()).where((task) => task.projectHashId == projectHashId).toList();

  testScreen('Can add, check and delete Task entries in the sheet opened from the EventCardTile', (tester) async {
    await pumpTile(tester, size: const Size(300, 300));
    expect(find.byType(TaskList), findsNothing);
    await tester.tap(find.text('No tasks'));
    await tester.pumpAndSettle();
    expect(find.byType(TaskList), findsOneWidget);

    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Write report');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect((await getTasks()).single.title, 'Write report');
    expect(find.text('Write report'), findsOneWidget);
    expect(find.text('0 / 1 tasks'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    expect((await getTasks()).single.isDone, isTrue);
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.text('1 / 1 tasks'), findsOneWidget);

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

  testScreen('Shows less content the smaller the card is', (tester) async {
    await db.taskDao.addTask(title: 'Task 1', projectHashId: projectHashId);
    double titleFontSize() => tester.widget<Text>(find.text('Work')).style!.fontSize!;

    // Big: everything with a larger font
    await pumpTile(tester, size: const Size(300, 100), recurring: true);
    expect(find.text('01:00 h'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(find.text('0 / 1 tasks'), findsOneWidget);
    final bigFontSize = titleFontSize();

    // Regular: duration and task button
    await pumpTile(tester, size: const Size(200, 75), recurring: true);
    expect(find.text('01:00 h'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(find.text('0 / 1 tasks'), findsOneWidget);
    expect(titleFontSize(), lessThan(bigFontSize));

    // Compact: only title and indicators
    await pumpTile(tester, size: const Size(80, 100), recurring: true);
    expect(find.text('Work'), findsOneWidget);
    expect(find.text('01:00 h'), findsNothing);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(find.text('0 / 1 tasks'), findsNothing);

    // Tiny: only indicators
    await pumpTile(tester, size: const Size(30, 100), recurring: true);
    expect(find.text('Work'), findsNothing);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testScreen('The title row is not cut off by the description and task button', (tester) async {
    // Height of a 1:30 h tile in the day view
    await pumpTile(tester, size: const Size(300, 90), description: 'Description');
    final title = tester.widget<Text>(find.text('Work'));
    final titleLineHeight = title.style!.fontSize! * title.style!.height!;
    expect(tester.getSize(find.text('Work')).height, greaterThanOrEqualTo(titleLineHeight - 0.5));
    expect(tester.getSize(find.text('01:00 h')).height, greaterThanOrEqualTo(titleLineHeight - 0.5));
    expect(find.text('No tasks'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testScreen('Tooltip and task button are only available if interactive', (tester) async {
    await pumpTile(tester, size: const Size(300, 100));
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('No tasks'), findsOneWidget);

    await pumpTile(tester, size: const Size(300, 100), interactive: false);
    expect(find.byType(Tooltip), findsNothing);
    expect(find.text('No tasks'), findsNothing);
    expect(find.text('01:00 h'), findsOneWidget);
  });

  testScreen('Title wraps over the available lines', (tester) async {
    int titleLines() => tester.widget<Text>(find.text('Work')).maxLines!;

    await pumpTile(tester, size: const Size(60, 24));
    expect(titleLines(), 1);

    await pumpTile(tester, size: const Size(60, 100));
    expect(titleLines(), greaterThan(1));
  });
}
