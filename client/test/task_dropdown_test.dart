import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  });

  tearDown(() async {
    await database.close();
  });

  Future<int> pumpTile(WidgetTester tester) async {
    final projectId = await database.projectDao.addProject(name: 'Work', color: Colors.teal);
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
              child: SizedBox(
                width: 200,
                height: 60,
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
    return projectId;
  }

  Future<List<Task>> getTasks(int projectId) async {
    return (await database.taskDao.getAllTasks()).where((task) => task.projectId == projectId).toList();
  }

  testWidgets('Can add, check and delete ToDo entries from the EventCardTile dropdown', (tester) async {
    final projectId = await pumpTile(tester);
    expect(find.text('0 Tasks'), findsOneWidget);

    // Open the menu and add a Task entry
    await tester.tap(find.text('0 Tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Write report');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    var tasks = await getTasks(projectId);
    expect(tasks.single.title, 'Write report');
    expect(tasks.single.isDone, isFalse);
    expect(find.text('1 Task'), findsOneWidget);

    // Menu is reopened after adding and lists the entry
    expect(find.text('Write report'), findsOneWidget);

    // Check off the entry
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    tasks = await getTasks(projectId);
    expect(tasks.single.isDone, isTrue);

    // Delete the entry
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(await getTasks(projectId), isEmpty);
    expect(find.text('Write report'), findsNothing);
    expect(find.text('0 Tasks'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
