import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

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

  Future<void> pumpTile(WidgetTester tester, {required Size size, bool recurring = false}) async {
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
                  recurring: recurring,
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

  testWidgets('Can add, check and delete Task entries in the sheet opened from the EventCardTile', (tester) async {
    await pumpTile(tester, size: const Size(300, 300));
    expect(find.byType(TaskList), findsNothing);
    expect(find.text('No tasks'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.checklist));
    await tester.pumpAndSettle();
    expect(find.byType(TaskList), findsOneWidget);

    await tester.tap(find.text('Add Task'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Write report');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    var tasks = await getTasks();
    expect(tasks.single.title, 'Write report');
    expect(find.text('Write report'), findsOneWidget);
    expect(find.text('0 / 1 tasks done'), findsOneWidget);

    // Check off the entry
    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    tasks = await getTasks();
    expect(tasks.single.isDone, isTrue);
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.text('1 / 1 tasks done'), findsOneWidget);

    // Delete the entry
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(await getTasks(), isEmpty);
    expect(find.text('Write report'), findsNothing);

    await unmount(tester);
  });

  testWidgets('Shows less content the smaller the card is', (tester) async {
    await database.taskDao.addTask(title: 'Task 1', projectId: projectId);

    // Regular: duration, recurrence and full task progress
    await pumpTile(tester, size: const Size(300, 100), recurring: true);
    expect(find.text('1:00 h'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(find.text('0 / 1 tasks done'), findsOneWidget);

    // Compact: no duration, short task progress
    await pumpTile(tester, size: const Size(100, 100), recurring: true);
    expect(find.text('1:00 h'), findsNothing);
    expect(find.byIcon(Icons.repeat), findsOneWidget);
    expect(find.text('0/1'), findsOneWidget);

    // Tiny: only title and task icon
    await pumpTile(tester, size: const Size(40, 100), recurring: true);
    expect(find.text('Work'), findsOneWidget);
    expect(find.byIcon(Icons.repeat), findsNothing);
    expect(find.byIcon(Icons.checklist), findsOneWidget);
    expect(find.text('0/1'), findsNothing);

    // Too short for the task icon
    await pumpTile(tester, size: const Size(300, 16));
    expect(find.text('Work'), findsOneWidget);
    expect(find.byIcon(Icons.checklist), findsNothing);
    expect(tester.takeException(), isNull);

    await unmount(tester);
  });

  testWidgets('Title wraps over the available lines', (tester) async {
    int titleLines() => tester.widget<Text>(find.text('Work')).maxLines!;

    await pumpTile(tester, size: const Size(40, 24));
    expect(titleLines(), 1);

    await pumpTile(tester, size: const Size(40, 100));
    expect(titleLines(), greaterThan(1));

    await unmount(tester);
  });
}
