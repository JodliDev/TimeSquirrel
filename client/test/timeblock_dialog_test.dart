import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/task_reminders/reminder_permission.dart';
import 'package:time_squirrel_client/widgets/description_form_field.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;
  /// How often the notification permission was requested
  var permissionRequests = 0;

  setUp(() async {
    permissionRequests = 0;
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: const Color(0xFF2196F3));
  });

  /// Adds a timeblock on 2026-10-20 and returns it
  Future<Timeblock> addBlock(
    String description,
    TimeOfDay start,
    TimeOfDay end, {
    String recurrence = recurrenceNone,
    DateTime? date,
    String? overrideFor,
  }) async {
    final id = await db.timeblockDao.addTimeblock(
      description: description,
      date: date ?? DateTime(2026, 10, 20),
      startTime: start,
      endTime: end,
      recurrence: recurrence,
      projectHashId: projectHashId,
      overrideFor: overrideFor,
    );
    return (await db.timeblockDao.getTimeblock(id))!;
  }

  /// Opens the [TimeblockDialog] of [block], shown on [date]
  Future<void> openDialog(WidgetTester tester, Timeblock block, {DateTime? date, bool premium = false}) async {
    await pumpScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () => TimeblockDialog.show(context, initialBlock: block, initialDate: date),
            child: const Text('Open'),
          ),
        ),
      ),
      db: db,
      premium: premium,
      overrides: [taskReminderPermissionProvider.overrideWithValue(() async => permissionRequests++)],
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  /// Changes the description in the open dialog and saves it
  Future<void> saveDescription(WidgetTester tester, String description) async {
    await tester.enterText(find.byType(DescriptionFormField), description);
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
  }

  testScreen('Non-recurring initialBlock directly opens TimeblockDialog without recurring choice dialog', (tester) async {
    final block = await addBlock('Single Meeting', const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0));
    await openDialog(tester, block);

    expect(find.text('Edit Recurring Timeblock'), findsNothing);
    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('This will add an exception for this day'), findsNothing);
    expect(find.text('Date'), findsOneWidget);
    expect(find.text('Recurrence'), findsOneWidget);
  });

  testScreen('Overrides can not change their day or recurrence', (tester) async {
    final base = await addBlock('Daily Meeting', const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0),
        recurrence: recurrenceDaily);
    final override = await addBlock('Moved Meeting', const TimeOfDay(hour: 12, minute: 0), const TimeOfDay(hour: 13, minute: 0),
        date: DateTime(2026, 10, 21), overrideFor: base.syncIdHash);
    await openDialog(tester, override);

    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('Date'), findsNothing);
    expect(find.text('Recurrence'), findsNothing);
  });

  testScreen('Saves whether a reminder is shown, and asks for the permission', (tester) async {
    final block = await addBlock('Meeting', const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0));
    await openDialog(tester, block, premium: true);

    final reminder = find.widgetWithText(SwitchListTile, 'Reminder');
    await tester.ensureVisible(reminder);
    await tester.tap(reminder);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await db.timeblockDao.getAllTimeblocks()).single.hasReminder, isTrue);
    expect(permissionRequests, 1);
  });

  testScreen('Team timeblocks have no reminder', (tester) async {
    await db.customStatement('UPDATE projects SET is_team = 1');
    final block = await addBlock('Meeting', const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0));
    await openDialog(tester, block, premium: true);
    expect(find.text('Edit Timeblock'), findsOneWidget);
    expect(find.text('Reminder'), findsNothing);
  });

  group('Recurring initialBlock', () {
    testScreen('shows prompt and choosing "All occurrences" allows normal edit', (tester) async {
      final block = await addBlock('Daily Standup', const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 9, minute: 30),
          recurrence: recurrenceDaily);
      await openDialog(tester, block, date: DateTime(2026, 10, 25));

      expect(find.text('Edit Recurring Timeblock'), findsOneWidget);
      expect(find.text('Do you want to edit all occurrences or only the one for this specific day?'), findsOneWidget);
      expect(find.text('Only this day'), findsOneWidget);
      await tester.tap(find.text('All occurrences'));
      await tester.pumpAndSettle();

      expect(find.text('Edit Recurring Timeblock'), findsNothing);
      expect(find.text('Edit Timeblock'), findsOneWidget);
      expect(find.text('This will add an exception for this day'), findsNothing);
      expect(find.text('Recurrence'), findsOneWidget);
      expect(find.text('End Recurrence'), findsOneWidget);
      expect(find.text('No end date'), findsOneWidget);

      await saveDescription(tester, 'Updated Daily Standup');

      final saved = (await db.timeblockDao.getAllTimeblocks()).single;
      expect(saved.id, block.id);
      expect(saved.description, 'Updated Daily Standup');
      expect(saved.overrideFor, isNull);
      expect(saved.exceptionDates, isEmpty);
    });

    testScreen('choosing "Only this day" creates exception Timeblock on save', (tester) async {
      final block = await addBlock('Daily Standup', const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 9, minute: 30),
          recurrence: recurrenceDaily);
      await openDialog(tester, block, date: DateTime(2026, 10, 25));

      await tester.tap(find.text('Only this day'));
      await tester.pumpAndSettle();
      expect(find.text('Recurrence'), findsNothing);

      await saveDescription(tester, 'Special Standup');

      final blocks = await db.timeblockDao.getAllTimeblocks();
      expect(blocks, hasLength(2));
      final original = blocks.firstWhere((b) => b.id == block.id);
      expect(original.description, 'Daily Standup');
      expect(original.recurrence, recurrenceDaily);
      expect(original.overrideFor, isNull);
      // The override has the same project, so the recurring timeblock does not need an exception date
      expect(original.exceptionDates, isEmpty);

      final exception = blocks.firstWhere((b) => b.id != block.id);
      expect(exception.description, 'Special Standup');
      expect(exception.recurrence, recurrenceNone);
      expect(exception.overrideFor, block.syncIdHash);
      expect(exception.date, DateTime(2026, 10, 25));
    });

    testScreen('choosing "Only this day" adds an exception date on delete', (tester) async {
      final block = await addBlock('Weekly Team Review', const TimeOfDay(hour: 14, minute: 0),
          const TimeOfDay(hour: 15, minute: 0), recurrence: recurrenceWeekly);
      await openDialog(tester, block, date: DateTime(2026, 10, 27));

      await tester.tap(find.text('Only this day'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.delete));
      await tester.pumpAndSettle();
      expect(find.text('Delete Timeblock'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();

      final original = (await db.timeblockDao.getAllTimeblocks()).single;
      expect(original.id, block.id);
      expect(original.description, 'Weekly Team Review');
      expect(original.recurrence, recurrenceWeekly);
      expect(original.overrideFor, isNull);
      expect(original.exceptionDates, [DateTime(2026, 10, 27)]);
    });
  });

  testScreen('weekdays of a weekly timeblock can be chosen, at least one is required', (tester) async {
    // 2026-10-20 is a Tuesday
    final block = await addBlock('Standup', const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0));
    await openDialog(tester, block);
    expect(find.byType(ActionChip), findsNothing);

    await tester.tap(find.text('Does not repeat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Repeats Weekly').last);
    await tester.pumpAndSettle();
    expect(find.text('Repeats on Tue'), findsOneWidget);

    await tester.ensureVisible(find.byType(ActionChip));
    await tester.tap(find.byType(ActionChip));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxMenuButton), findsNWidgets(7));

    // The menu stays open while days are changed
    Future<void> toggle(String day) async {
      await tester.tap(find.widgetWithText(CheckboxMenuButton, day));
      await tester.pumpAndSettle();
    }
    await toggle('Tuesday');
    expect(find.text('Repeats on Tue'), findsOneWidget);
    await toggle('Thursday');
    await toggle('Monday');
    await toggle('Tuesday');
    expect(find.text('Repeats on Mon, Thu'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxMenuButton), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    final saved = (await db.timeblockDao.getAllTimeblocks()).single;
    expect(saved.recurrence, recurrenceWeekly);
    expect(saved.weekdays, 'MO,TH');
    expect(saved.date, DateTime(2026, 10, 22));
  });
}
