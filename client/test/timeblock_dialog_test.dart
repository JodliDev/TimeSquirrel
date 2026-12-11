import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';
import 'package:time_squirrel_client/widgets/description_form_field.dart';

void main() {
  late AppDatabase database;
  late String projId;

  /// Inserts a project and returns its syncIdHash
  Future<String> insertProject(ProjectsCompanion project) async =>
      (await database.projectDao.getProjectById(await database.projectDao.insertProject(project)))!.syncIdHash;

  setUp(() async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);

    projId = await insertProject(
      ProjectsCompanion.insert(
        name: 'Work',
        color: const Color(0xFF2196F3),
      ),
    );
  });

  tearDown(() => database.close());

  Widget createTestWidget(Widget child) {
    return ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets('Non-recurring initialBlock directly opens TimeblockDialog without recurring choice dialog',
      (tester) async {
    await database.timeblockDao.addTimeblock(
      description: 'Single Meeting',
      date: DateTime(2026, 10, 20),
      startTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 10, 0)),
      endTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 11, 0)),
      recurrence: recurrenceNone,
      projectHashId: projId,
    );
    final block = (await database.timeblockDao.getAllTimeblocks()).first;

    await tester.pumpWidget(createTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => TimeblockDialog.show(context, initialBlock: block),
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Recurring Timeblock'), findsNothing);
    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('This will add an exception for this day'), findsNothing);
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Recurrence'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Overrides can not change their day or recurrence', (tester) async {
    final baseId = await database.timeblockDao.addTimeblock(
      description: 'Daily Meeting',
      date: DateTime(2026, 10, 20),
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 11, minute: 0),
      recurrence: recurrenceDaily,
      projectHashId: projId,
    );
    final base = (await database.timeblockDao.getTimeblock(baseId))!;
    final overrideId = await database.timeblockDao.addTimeblock(
      description: 'Moved Meeting',
      date: DateTime(2026, 10, 21),
      startTime: const TimeOfDay(hour: 12, minute: 0),
      endTime: const TimeOfDay(hour: 13, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projId,
      overrideFor: base.syncIdHash,
    );
    final override = (await database.timeblockDao.getTimeblock(overrideId))!;

    await tester.pumpWidget(createTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => TimeblockDialog.show(context, initialBlock: override),
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('Date'), findsNothing);
    expect(find.text('Recurrence'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock shows prompt and choosing "All occurrences" allows normal edit',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      description: 'Daily Standup',
      date: DateTime(2026, 10, 20),
      startTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 9, 0)),
      endTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 9, 30)),
      recurrence: recurrenceDaily,
      projectHashId: projId,
    );
    final block = (await database.timeblockDao.getAllTimeblocks()).first;

    await tester.pumpWidget(createTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: DateTime(2026, 10, 25),
          ),
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Recurring Timeblock'), findsOneWidget);
    expect(find.text('Do you want to edit all occurrences or only the one for this specific day?'), findsOneWidget);
    expect(find.text('All occurrences'), findsOneWidget);
    expect(find.text('Only this day'), findsOneWidget);

    // Tap "All occurrences"
    await tester.tap(find.text('All occurrences'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Recurring Timeblock'), findsNothing);
    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('This will add an exception for this day'), findsNothing);
    expect(find.text('Recurrence'), findsOneWidget);
    expect(find.text('End Recurrence'), findsOneWidget);
    expect(find.text('No end date'), findsOneWidget);

    // Edit description
    await tester.enterText(find.byType(DescriptionFormField), 'Updated Daily Standup');
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 1);
    expect(blocks.first.id, blockId);
    expect(blocks.first.description, 'Updated Daily Standup');
    expect(blocks.first.overrideFor, isNull);
    expect(blocks.first.exceptionDates, isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock: choosing "Only this day" creates exception Timeblock on save',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      description: 'Daily Standup',
      date: DateTime(2026, 10, 20),
      startTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 9, 0)),
      endTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 9, 30)),
      recurrence: recurrenceDaily,
      projectHashId: projId,
    );
    final block = (await database.timeblockDao.getTimeblock(blockId))!;

    await tester.pumpWidget(createTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: DateTime(2026, 10, 25),
          ),
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Tap "Only this day"
    await tester.tap(find.text('Only this day'));
    await tester.pumpAndSettle();

    expect(find.text('Recurrence'), findsNothing);

    // Change description and save
    await tester.enterText(find.byType(DescriptionFormField), 'Special Standup');
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 2);

    final original = blocks.firstWhere((b) => b.id == blockId);
    expect(original.description, 'Daily Standup');
    expect(original.recurrence, recurrenceDaily);
    expect(original.overrideFor, isNull);
    // The override has the same project, so the recurring timeblock does not need an exception date
    expect(original.exceptionDates, isEmpty);

    final exception = blocks.firstWhere((b) => b.id != blockId);
    expect(exception.description, 'Special Standup');
    expect(exception.recurrence, recurrenceNone);
    expect(exception.overrideFor, block.syncIdHash);
    expect(exception.date, DateTime(2026, 10, 25));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock: choosing "Only this day" adds an exception date on delete',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      description: 'Weekly Team Review',
      date: DateTime(2026, 10, 20),
      startTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 14, 0)),
      endTime: TimeOfDay.fromDateTime(DateTime(2026, 10, 20, 15, 0)),
      recurrence: recurrenceWeekly,
      projectHashId: projId,
    );
    final block = (await database.timeblockDao.getTimeblock(blockId))!;

    await tester.pumpWidget(createTestWidget(
      Builder(
        builder: (context) => ElevatedButton(
          onPressed: () => TimeblockDialog.show(
            context,
            initialBlock: block,
            initialDate: DateTime(2026, 10, 27),
          ),
          child: const Text('Open'),
        ),
      ),
    ));

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Tap "Only this day"
    await tester.tap(find.text('Only this day'));
    await tester.pumpAndSettle();

    // Tap Delete
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    // Confirm Delete in confirmation dialog
    expect(find.text('Delete Timeblock'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 1);

    final original = blocks.single;
    expect(original.id, blockId);
    expect(original.description, 'Weekly Team Review');
    expect(original.recurrence, recurrenceWeekly);
    expect(original.overrideFor, isNull);
    expect(original.exceptionDates, [DateTime(2026, 10, 27)]);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
