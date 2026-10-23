import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';

void main() {
  late AppDatabase database;
  late int projId;

  setUp(() async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);

    projId = await database.projectDao.insertProject(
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
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets('Non-recurring initialBlock directly opens TimeblockDialog without recurring choice dialog',
      (tester) async {
    await database.timeblockDao.addTimeblock(
      title: 'Single Meeting',
      date: DateTime(2026, 10, 20),
      startTime: DateTime(2026, 10, 20, 10, 0),
      endTime: DateTime(2026, 10, 20, 11, 0),
      recurrence: recurrenceNone,
      color: Colors.blue,
      projectId: projId,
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
    expect(find.text('Recurrence'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock shows prompt and choosing "All occurrences" allows normal edit',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      title: 'Daily Standup',
      date: DateTime(2026, 10, 20),
      startTime: DateTime(2026, 10, 20, 9, 0),
      endTime: DateTime(2026, 10, 20, 9, 30),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: projId,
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

    // Expand additional options and edit title
    await tester.ensureVisible(find.text('Additional Options'));
    await tester.tap(find.text('Additional Options'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField), 'Updated Daily Standup');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 1);
    expect(blocks.first.id, blockId);
    expect(blocks.first.title, 'Updated Daily Standup');
    expect(blocks.first.overrideFor, isNull);
    expect(blocks.first.overrideDeletion, isFalse);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock: choosing "Only this day" creates exception Timeblock on save',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      title: 'Daily Standup',
      date: DateTime(2026, 10, 20),
      startTime: DateTime(2026, 10, 20, 9, 0),
      endTime: DateTime(2026, 10, 20, 9, 30),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: projId,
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

    // Expand additional options and change title and save
    await tester.tap(find.text('Additional Options'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Special Standup');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 2);

    final original = blocks.firstWhere((b) => b.id == blockId);
    expect(original.title, 'Daily Standup');
    expect(original.recurrence, recurrenceDaily);
    expect(original.overrideFor, isNull);

    final exception = blocks.firstWhere((b) => b.id != blockId);
    expect(exception.title, 'Special Standup');
    expect(exception.recurrence, recurrenceNone);
    expect(exception.overrideFor, block.syncIdHash);
    expect(exception.overrideDeletion, isFalse);
    expect(exception.date, DateTime(2026, 10, 25));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recurring initialBlock: choosing "Only this day" creates deletion exception on delete',
      (tester) async {
    final blockId = await database.timeblockDao.addTimeblock(
      title: 'Weekly Team Review',
      date: DateTime(2026, 10, 20),
      startTime: DateTime(2026, 10, 20, 14, 0),
      endTime: DateTime(2026, 10, 20, 15, 0),
      recurrence: recurrenceWeekly,
      color: Colors.blue,
      projectId: projId,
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
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Confirm Delete in confirmation dialog
    expect(find.text('Delete Timeblock'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 2);

    final original = blocks.firstWhere((b) => b.id == blockId);
    expect(original.title, 'Weekly Team Review');
    expect(original.recurrence, recurrenceWeekly);
    expect(original.overrideFor, isNull);

    final deletionException = blocks.firstWhere((b) => b.id != blockId);
    expect(deletionException.recurrence, recurrenceNone);
    expect(deletionException.overrideFor, block.syncIdHash);
    expect(deletionException.overrideDeletion, isTrue);
    expect(deletionException.date, DateTime(2026, 10, 27));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
