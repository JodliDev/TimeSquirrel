import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;
  /// The time all tests run at (a Wednesday), so the shown day and the running timeblock do not depend on the real time
  final now = DateTime(2026, 5, 13, 12, 15);
  final today = normalizeDate(now);

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: const Color(0xFF2196F3));
  });

  /// Adds a timeblock on [date] from [start] to [end] and returns it
  Future<Timeblock> addBlock(
    String description,
    DateTime date,
    TimeOfDay start,
    TimeOfDay end, {
    String recurrence = recurrenceNone,
    String? overrideFor,
  }) async {
    final id = await db.timeblockDao.addTimeblock(
      description: description,
      date: date,
      startTime: start,
      endTime: end,
      recurrence: recurrence,
      projectHashId: projectHashId,
      overrideFor: overrideFor,
    );
    return (await db.timeblockDao.getTimeblock(id))!;
  }

  testScreen('Home screen renders timeline with drawer containing Home, Calendar, and Settings', at: now, (tester) async {
    await pumpApp(tester, db: db);

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('00:00'), findsWidgets);
    expect(find.text('12:00'), findsOneWidget);

    tester.firstState<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testScreen('Home screen summary fits a narrow window', at: now, (tester) async {
    setScreenSize(tester, const Size(150, 600));
    await pumpApp(tester, db: db);

    expect(find.textContaining('Planned'), findsOneWidget);
    expect(find.textContaining('Tracked'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testScreen('Home screen displays timeblock entries of current day and considers recurrence', at: now, (tester) async {
    await addBlock('Today Meeting', today, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0));
    await addBlock('Daily Standup', addDays(today, -3), const TimeOfDay(hour: 9, minute: 0),
        const TimeOfDay(hour: 9, minute: 30), recurrence: recurrenceDaily);
    await addBlock('Weekly Review', addDays(today, -7), const TimeOfDay(hour: 14, minute: 0),
        const TimeOfDay(hour: 15, minute: 0), recurrence: recurrenceWeekly);
    // Repeats on another weekday
    await addBlock('Other Day Sync', addDays(today, -6), const TimeOfDay(hour: 16, minute: 0),
        const TimeOfDay(hour: 17, minute: 0), recurrence: recurrenceWeekly);
    await addBlock('Tomorrow Event', addDays(today, 1), const TimeOfDay(hour: 13, minute: 0),
        const TimeOfDay(hour: 14, minute: 0));

    await pumpApp(tester, db: db);

    expect(find.text('Today Meeting'), findsOneWidget);
    expect(find.text('Daily Standup'), findsOneWidget);
    expect(find.text('Weekly Review'), findsOneWidget);
    expect(find.text('Other Day Sync'), findsNothing);
    expect(find.text('Tomorrow Event'), findsNothing);

    // A block that is running now is visible at the initial scroll position
    await addBlock('Immediate Block', today, const TimeOfDay(hour: 12, minute: 0), const TimeOfDay(hour: 12, minute: 30));
    await tester.pumpAndSettle();

    // Only the Text of the timeline card: the block is running, so its description is also prefilled in the text
    // field of the recording controls
    final timelineLabel = find.byWidgetPredicate((widget) => widget is Text && widget.data == 'Immediate Block');
    expect(timelineLabel, findsOneWidget);
    await tester.tap(timelineLabel);
    await tester.pumpAndSettle();

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Immediate Block'), findsWidgets);
  });

  testScreen('Home screen displays overridden timeblock and omits recurring block on that day', at: now, (tester) async {
    final daily = await addBlock('Daily Original', addDays(today, -2), const TimeOfDay(hour: 10, minute: 0),
        const TimeOfDay(hour: 11, minute: 0), recurrence: recurrenceDaily);
    await addBlock('Today Exception', today, const TimeOfDay(hour: 14, minute: 0), const TimeOfDay(hour: 15, minute: 0),
        overrideFor: daily.syncIdHash);

    await pumpApp(tester, db: db);

    expect(find.text('Today Exception'), findsOneWidget);
    expect(find.text('Daily Original'), findsNothing);
  });

  testScreen('Home screen omits recurring timeblock on its exception dates', at: now, (tester) async {
    final daily = await addBlock('Daily Standup', addDays(today, -2), const TimeOfDay(hour: 10, minute: 0),
        const TimeOfDay(hour: 11, minute: 0), recurrence: recurrenceDaily);
    await db.timeblockDao.addExceptionDate(daily, today);

    await pumpApp(tester, db: db);

    expect(find.text('Daily Standup'), findsNothing);
  });
}
