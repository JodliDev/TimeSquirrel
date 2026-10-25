import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:time_squirrel_client/widgets/task_dropdown_button.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/widgets/task_entry_row.dart';

void main() {
  late AppDatabase database;
  late int projectId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    projectId = await database.projectDao.addProject(name: 'Work', color: Colors.teal);
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> pumpTile(WidgetTester tester, {required Size size}) async {
    final now = DateTime(2026, 10, 24, 10);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SizedBox.fromSize(
                size: size,
                child: EventCardTile(
                  startTime: now,
                  endTime: now.add(const Duration(hours: 1)),
                  title: 'Work',
                  color: Colors.teal,
                  projectId: projectId,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  Future<List<Task>> getTasks() async {
    return (await database.taskDao.getAllTasks()).where((task) => task.projectId == projectId).toList();
  }

  testWidgets('Can add, check and delete Task entries directly in the EventCardTile', (tester) async {
    await pumpTile(tester, size: const Size(300, 300));
    expect(find.byType(TaskDropdownButton), findsNothing);

    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Write report');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    var tasks = await getTasks();
    expect(tasks.single.title, 'Write report');
    expect(find.text('Write report'), findsOneWidget);

    // Check off the entry
    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    tasks = await getTasks();
    expect(tasks.single.isDone, isTrue);
    expect(find.byIcon(Icons.check_box), findsOneWidget);

    // Delete the entry
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(await getTasks(), isEmpty);
    expect(find.text('Write report'), findsNothing);

    await unmount(tester);
  });

  testWidgets('Only shows as many Task entries as fit and lists the rest in a dropdown', (tester) async {
    for (var i = 1; i <= 3; i++) {
      await database.taskDao.addTask(title: 'Task $i', projectId: projectId);
    }
    // Room for title, time and three rows: "Add Task", one task and "Show 2 more"
    await pumpTile(tester, size: const Size(300, 120));

    expect(find.text('Add Task'), findsOneWidget);
    expect(find.text('Task 1'), findsOneWidget);
    expect(find.text('Task 2'), findsNothing);
    expect(find.text('Task 3'), findsNothing);
    expect(find.text('Show 2 more'), findsOneWidget);

    await tester.tap(find.text('Show 2 more'));
    await tester.pumpAndSettle();
    expect(find.text('Task 2'), findsOneWidget);
    expect(find.text('Task 3'), findsOneWidget);

    // Deleting a task from the menu frees space, so all tasks fit into the card
    await tester.tap(find.descendant(
      of: find.ancestor(of: find.text('Task 3'), matching: find.byType(TaskEntryRow)),
      matching: find.byIcon(Icons.delete_outline),
    ));
    await tester.pumpAndSettle();
    expect((await getTasks()).length, 2);
    expect(find.text('Task 2'), findsOneWidget);
    expect(find.byType(TaskDropdownButton), findsNothing);

    await unmount(tester);
  });

  testWidgets('Font size depends on the size of the card', (tester) async {
    double titleFontSize() => tester.widget<Text>(find.text('Work')).style!.fontSize!;

    await pumpTile(tester, size: const Size(80, 300));
    final smallFontSize = titleFontSize();

    await pumpTile(tester, size: const Size(200, 300));
    final largeFontSize = titleFontSize();

    expect(largeFontSize, greaterThan(smallFontSize));

    await unmount(tester);
  });
}
