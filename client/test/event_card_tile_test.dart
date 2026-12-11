import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

void main() {
  late AppDatabase database;
  late String projectHashId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    final id = await database.projectDao.addProject(name: 'Work', color: Colors.teal);
    projectHashId = (await database.projectDao.getProjectById(id))!.syncIdHash;
  });

  tearDown(() async {
    await database.close();
  });

  Future<void> pumpTile(WidgetTester tester, {required Size size, bool recurring = false, bool interactive = true}) async {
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
                  projectHashId: projectHashId,
                  recurring: recurring,
                  interactive: interactive,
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
    return (await database.taskDao.getAllTasks()).where((task) => task.projectHashId == projectHashId).toList();
  }

  testWidgets('Can add, check and delete Task entries in the sheet opened from the EventCardTile', (tester) async {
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

    var tasks = await getTasks();
    expect(tasks.single.title, 'Write report');
    expect(find.text('Write report'), findsOneWidget);
    expect(find.text('0 / 1 tasks'), findsOneWidget);

    // Check off the entry
    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    tasks = await getTasks();
    expect(tasks.single.isDone, isTrue);
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    expect(find.text('1 / 1 tasks'), findsOneWidget);

    // Delete the entry
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(await getTasks(), isEmpty);
    expect(find.text('Write report'), findsNothing);

    await unmount(tester);
  });

  testWidgets('Shows less content the smaller the card is', (tester) async {
    await database.taskDao.addTask(title: 'Task 1', projectHashId: projectHashId);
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

    await unmount(tester);
  });

  testWidgets('Tooltip and task button are only available if interactive', (tester) async {
    await pumpTile(tester, size: const Size(300, 100));
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('No tasks'), findsOneWidget);

    await pumpTile(tester, size: const Size(300, 100), interactive: false);
    expect(find.byType(Tooltip), findsNothing);
    expect(find.text('No tasks'), findsNothing);
    expect(find.text('01:00 h'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('Title wraps over the available lines', (tester) async {
    int titleLines() => tester.widget<Text>(find.text('Work')).maxLines!;

    await pumpTile(tester, size: const Size(60, 24));
    expect(titleLines(), 1);

    await pumpTile(tester, size: const Size(60, 100));
    expect(titleLines(), greaterThan(1));

    await unmount(tester);
  });
}
