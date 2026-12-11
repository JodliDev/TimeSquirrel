import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/screens/calendar_screen.dart';
import 'package:time_squirrel_client/widgets/recording_dialog.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalender/kalender.dart' show KalenderView, MonthBody, MultiDayPortalOverlayButton;
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material show Theme;
import 'package:time_squirrel_client/theme.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

  /// Inserts a project and returns its syncIdHash
  Future<String> insertProject(ProjectsCompanion project) async =>
      (await database.projectDao.getProjectById(await database.projectDao.insertProject(project)))!.syncIdHash;

  Widget createTestWidget() {
    return ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: CalendarScreen(),
      ),
    );
  }

  testWidgets('Calendar screen renders with kalender week view and timeline', (tester) async {
    // Set a good screen size for test
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    expect(find.text('Calendar'), findsOneWidget);
    expect(find.byType(CalendarScreen), findsOneWidget);
    expect(find.byIcon(Icons.today), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Kalender uses the dark app theme', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final appTheme = buildAppTheme(Brightness.dark);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
      ],
      child: MaterialApp(
        theme: appTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const CalendarScreen(),
      ),
    ));
    await tester.pumpAndSettle();

    // Kalender reads the theme of flutter/material, not the one of material_ui
    final kalenderTheme = flutter_material.Theme.of(tester.element(find.byType(KalenderView)));
    expect(kalenderTheme.brightness, Brightness.dark);
    expect(kalenderTheme.colorScheme.onSurface, appTheme.colorScheme.onSurface);
    expect(kalenderTheme.textTheme.labelMedium?.color, appTheme.textTheme.labelMedium?.color);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Small screens select the calendar view from a drop down', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    expect(find.byType(SegmentedButton<CalendarViewType>), findsNothing);
    expect(find.text('Day'), findsNothing);
    // Compact screens start with the day view
    expect(find.byIcon(Icons.view_day_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.view_day_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.text('Day'), findsNothing);
    expect(find.byIcon(Icons.calendar_view_month_outlined), findsOneWidget);
    expect(find.byType(MonthBody), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can toggle between Day view and Week view and swipe days in Day view', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Toggle to Day view
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();

    // Toggle back to Week view
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();

    // Toggle back to Day view again
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();

    // Perform swipe left gesture in Day view to navigate to next day
    await tester.fling(find.byType(CalendarScreen), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();

    // Perform swipe right gesture to navigate back
    await tester.fling(find.byType(CalendarScreen), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can add a timeblock via dialog and display it on Calendar', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Tap an empty slot in the calendar to open the add dialog
    await tester.tap(find.byWidgetPredicate(
      (w) => w.runtimeType.toString() == 'DayDraggable',
    ).first);
    await tester.pumpAndSettle();

    expect(find.text('Add Timeblock'), findsWidgets);
    expect(find.byType(TimeblockDialog), findsOneWidget);

    // Select the add new project entry of the project field
    await tester.tap(find.byType(ProjectAutocompleteFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add new project...').last);
    await tester.pumpAndSettle();

    // Enter project name
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Project Name'),
      'Sprint Retrospective',
    );
    await tester.pumpAndSettle();

    // Tap Add in project dialog (the topmost Add button)
    await tester.tap(find.widgetWithText(FilledButton, 'Add').last);
    await tester.pumpAndSettle();

    // Tap Add in timeblock dialog
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    // Verify dialog closed and timeblock is in database
    final blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.length, 1);
    expect(blocks.first.projectHashId, isNotNull);

    // Verify rendered on screen (scroll if needed)
    await tester.scrollUntilVisible(
      find.text('Sprint Retrospective'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Sprint Retrospective'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can edit and delete a timeblock from Calendar', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(
      ProjectsCompanion.insert(
        name: 'Work',
        color: const Color(0xFF2196F3),
      ),
    );

    final today = DateTime.now();
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Original Block'),
        date: DateTime(today.year, today.month, today.day),
        startTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 10, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 11, 0)),
        projectHashId: projId,
        recurrence: recurrenceNone,
      ),
    );

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Original Block'),
      50,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Original Block'), findsOneWidget);

    // Tap to open edit dialog
    await tester.tap(find.text('Original Block'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Timeblock'), findsOneWidget);

    // Modify title override
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description (optional)'),
      'Modified Block',
    );
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    // Ensure we are viewing today's week
    await tester.tap(find.byIcon(Icons.today));
    await tester.pumpAndSettle();

    expect(find.text('Modified Block'), findsOneWidget);
    var blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.first.description, 'Modified Block');

    // Open again to delete
    await tester.tap(find.text('Modified Block'));
    await tester.pumpAndSettle();

    // Tap Delete button in dialog
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();

    // Tap Delete button in confirmation dialog (the topmost one)
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    // Verify deleted
    blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks, isEmpty);
    expect(find.text('Modified Block'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Daily recurring timeblock displays on calendar', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final today = DateTime.parse('2026-06-23T02:00:00Z'); //2026-10-25 is a daylight savings event
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Daily Meeting'),
        date: DateTime(today.year, today.month, today.day),
        startTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 10, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 11, 0)),
        recurrence: recurrenceDaily,
        projectHashId: projId,
      ),
    );

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // In week view, daily meeting appears across multiple days
    expect(find.text('Daily Meeting'), findsWidgets);

    // Toggle to Day view
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();

    // In Day view, daily meeting appears on the single day
    await tester.scrollUntilVisible(
      find.text('Daily Meeting'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Daily Meeting'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Month view shows timeblocks, but only recordings in the recordings tab', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final planningId = await insertProject(ProjectsCompanion.insert(
      name: 'Planning',
      color: const Color(0xFF2196F3),
    ));
    final developmentId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      date: today,
      startTime: const TimeOfDay(hour: 0, minute: 0),
      endTime: const TimeOfDay(hour: 1, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: planningId,
    ));
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: developmentId,
      date: today,
      startTime: const WallTime(hour: 0, minute: 0),
      endTime: const Value(WallTime(hour: 0, minute: 30)),
    ));

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();

    expect(find.text('Planning'), findsOneWidget);
    expect(find.text('Development'), findsNothing);

    await tester.tap(find.text('Recordings'));
    await tester.pumpAndSettle();
    expect(find.text('Planning'), findsNothing);
    expect(find.text('Development'), findsOneWidget);

    // Timeblocks are shown in the background again in the week view
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.text('Planning'), findsOneWidget);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.text('Planning'), findsNothing);

    await tester.tap(find.text('Timeblocks'));
    await tester.pumpAndSettle();
    expect(find.text('Planning'), findsOneWidget);
    expect(find.text('Development'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Month view shows titles and opens the overflow of a full day', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Planning',
      color: const Color(0xFF2196F3),
    ));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    const entryCount = 15;
    for (var hour = 0; hour < entryCount; hour++) {
      await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
        description: Value('Description $hour'),
        date: today,
        startTime: TimeOfDay(hour: hour, minute: 0),
        endTime: TimeOfDay(hour: hour, minute: 30),
        recurrence: recurrenceNone,
        projectHashId: projId,
      ));
    }

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();

    // The description does not squeeze the title out of the small month tiles
    final titles = find.text('Planning');
    expect(titles, findsWidgets);
    expect(tester.getSize(titles.first).height, greaterThan(10));

    // The button for the hidden entries needs a Material from flutter/material
    expect(tester.takeException(), isNull);
    final overflowButton = find.byType(MultiDayPortalOverlayButton);
    expect(overflowButton, findsOneWidget);
    // No ensureVisible: it scrolls the PageView of the month view to the next month
    await tester.tap(overflowButton);
    await tester.pumpAndSettle();
    expect(find.text('Planning').evaluate().length, greaterThan(entryCount));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recordings tab shows timeblocks in the background and opens recordings', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      description: const Value('Planned work'),
      date: today,
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 12, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projId,
    ));
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projId,
      description: const Value('Tracked work'),
      date: today,
      startTime: const WallTime(hour: 10, minute: 15),
      endTime: const Value(WallTime(hour: 11, minute: 30)),
    ));

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // The timeblocks tab does not show recordings
    expect(find.text('Tracked work'), findsNothing);

    await tester.tap(find.text('Recordings'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Tracked work'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    // The timeblock is only shown faintly with its project name, the recording with all its details
    expect(find.text('Planned work'), findsNothing);
    expect(find.text('Development'), findsNWidgets(2));

    await tester.tap(find.text('Tracked work'));
    await tester.pumpAndSettle();
    expect(find.byType(RecordingDialog), findsOneWidget);
    expect(find.byType(TimeblockDialog), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Tapping the recordings calendar besides a recording adds a new recording', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
    // Yesterday, so that the new recording never starts in the future, whatever time the test runs at
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      date: yesterday,
      startTime: const TimeOfDay(hour: 0, minute: 0),
      endTime: const TimeOfDay(hour: 2, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projId,
    ));
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projId,
      description: const Value('Tracked work'),
      date: yesterday,
      startTime: const WallTime(hour: 0, minute: 0),
      endTime: const Value(WallTime(hour: 1, minute: 0)),
    ));

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recordings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Tracked work'),
      -50,
      scrollable: find.byType(Scrollable).last,
    );

    // Tap the faint timeblock to the left of the recording
    final recordingRect = tester.getRect(find.text('Tracked work'));
    await tester.tapAt(Offset(recordingRect.left - 30, recordingRect.center.dy));
    await tester.pumpAndSettle();

    expect(find.text('Add Recording'), findsOneWidget);
    expect(find.byType(TimeblockDialog), findsNothing);

    await tester.tap(find.byType(ProjectAutocompleteFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Development').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.byType(RecordingDialog), findsNothing);
    final recordings = await database.recordingDao.getAllRecordings();
    expect(recordings.length, 2);
    final added = recordings.firstWhere((recording) => recording.description == null);
    expect(added.projectHashId, projId);
    expect(added.date, yesterday);
    expect(added.startTime.hour, 0);
    expect(added.endTime, isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Only recordings can be moved and resized in the recordings tab', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
    final now = DateTime.now();
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final timeblockId = await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      date: yesterday,
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 12, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projId,
    ));
    final recordingId = await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projId,
      description: const Value('Tracked work'),
      date: yesterday,
      startTime: const WallTime(hour: 10, minute: 0),
      endTime: const Value(WallTime(hour: 11, minute: 0)),
    ));
    final timeblockDraggable = find.byKey(Key('DayEventTile-RescheduleDraggable-${timeblockId}_${yesterday.year}_${yesterday.month}_${yesterday.day}'));
    final recordingDraggable = find.byKey(Key('DayEventTile-RescheduleDraggable-recording_$recordingId'));

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Development'),
      50,
      scrollable: find.byType(Scrollable).last,
    );

    // In the timeblocks tab, the timeblock is movable
    expect(timeblockDraggable, findsOneWidget);
    expect(recordingDraggable, findsNothing);

    await tester.tap(find.text('Recordings'));
    await tester.pumpAndSettle();

    // In the recordings tab, only the recording is movable
    expect(timeblockDraggable, findsNothing);
    expect(recordingDraggable, findsOneWidget);

    // Switching back makes the timeblock movable again
    await tester.tap(find.text('Timeblocks'));
    await tester.pumpAndSettle();
    expect(timeblockDraggable, findsOneWidget);
    expect(recordingDraggable, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can swipe between days in Day view', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final today = DateTime.now();
    final tomorrow = today.add(const Duration(days: 1));

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Tomorrow Only Task'),
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        startTime: TimeOfDay.fromDateTime(DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 15, 0)),
        recurrence: recurrenceNone,
        projectHashId: projId,
      ),
    );

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Switch to Day view
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();

    // Today should not have 'Tomorrow Only Task'
    expect(find.text('Tomorrow Only Task'), findsNothing);

    // Swipe left to go to tomorrow
    await tester.fling(find.byType(CalendarScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();

    // Tomorrow's task should now be visible on tomorrow's page
    await tester.scrollUntilVisible(
      find.text('Tomorrow Only Task'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Tomorrow Only Task'), findsOneWidget);

    // Swipe right to go back to today
    await tester.fling(find.byType(CalendarScreen), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();

    expect(find.text('Tomorrow Only Task'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Can resize a timeblock using resize handles', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final today = DateTime.now();
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Resizable Task'),
        date: DateTime(today.year, today.month, today.day),
        startTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 10, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(today.year, today.month, today.day, 11, 0)),
        recurrence: recurrenceNone,
        projectHashId: projId,
      ),
    );

    await tester.pumpWidget(createTestWidget());
    await tester.pumpAndSettle();

    // Ensure we are viewing today's week
    await tester.tap(find.byIcon(Icons.today));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Resizable Task'),
      50,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Resizable Task'), findsOneWidget);

    // Hover over the tile using mouse pointer to reveal resize handles
    final tileCenter = tester.getCenter(find.text('Resizable Task'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tileCenter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == 'ResizeHandleWidget',
      ),
      findsWidgets,
    );
    expect(find.text('Resizable Task'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  group('recordings of team members', () {
    const ownUserId = 1;
    const bob = TeamMember(userId: 7, userLabel: 'Bob');

    /// Inserts a one hour recording from [hour] on that was created by [userId]
    Future<void> insertRecording(String projectHashId, String description, int hour, {int? userId}) async {
      final id = await database.recordingDao.insertRecording(RecordingsCompanion.insert(
        projectHashId: projectHashId,
        description: Value(description),
        date: normalizeDate(DateTime.now()),
        startTime: WallTime(hour: hour, minute: 0),
        endTime: Value(WallTime(hour: hour + 1, minute: 0)),
      ));
      await (database.update(database.recordings)..where((r) => r.id.equals(id))).write(RecordingsCompanion(userId: Value(userId)));
    }

    setUp(() async {
      await database.syncStates.saveConnection(url: 'http://testserver.com', userId: ownUserId, userToken: 'name', token: 'token');
      final personal = await insertProject(ProjectsCompanion.insert(name: 'Personal', color: const Color(0xFF4CAF50)));
      final team = await insertProject(
          ProjectsCompanion.insert(name: 'Team', color: const Color(0xFF2196F3), isTeam: const Value(true)));
      await insertRecording(personal, 'Own personal', 9);
      await insertRecording(team, 'Of Bob', 10, userId: bob.userId);
      await insertRecording(team, 'Own team', 11, userId: ownUserId);
      await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
        description: const Value('Planned by Bob'),
        date: normalizeDate(DateTime.now()),
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 13, minute: 0),
        recurrence: recurrenceNone,
        projectHashId: team,
      ));
    });

    Future<void> pumpCalendar(WidgetTester tester, {TeamMember? member}) async {
      tester.view.physicalSize = const Size(1000, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      await tester.pumpWidget(ProviderScope(
        overrides: [AppDatabase.provider.overrideWith((ref) => database)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CalendarScreen(member: member),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
    }

    Future<void> showRecordingsAt(WidgetTester tester, String description) async {
      await tester.tap(find.text('Recordings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text(description), 50, scrollable: find.byType(Scrollable).last);
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    }

    test('only the recordings of the own user are own recordings', () async {
      final own = await database.recordingDao.watchOwnRecordings(ownUserId).first;
      expect(own.map((r) => r.description), unorderedEquals(['Own personal', 'Own team']));
      final ofBob = await database.recordingDao.watchRecordingsOfMember(bob.userId).first;
      expect(ofBob.map((r) => r.description), ['Of Bob']);
      // Without sync, there are no recordings of others (team recordings without user are own recordings as well)
      expect((await database.recordingDao.watchOwnRecordings(null).first).map((r) => r.description), ['Own personal']);
    });

    testWidgets('the own calendar only shows own recordings', (tester) async {
      await pumpCalendar(tester);
      await showRecordingsAt(tester, 'Own personal');
      await tester.scrollUntilVisible(find.text('Own team'), 50, scrollable: find.byType(Scrollable).last);
      expect(find.text('Own personal'), findsOneWidget);
      expect(find.text('Of Bob'), findsNothing);
      expect(find.byType(DrawerButton), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('the calendar of a member shows all timeblocks and the recordings of the member', (tester) async {
      await pumpCalendar(tester, member: bob);
      expect(find.text('Calendar of Bob'), findsOneWidget);
      expect(find.byType(DrawerButton), findsNothing);
      await tester.scrollUntilVisible(find.text('Planned by Bob'), 50, scrollable: find.byType(Scrollable).last);

      await showRecordingsAt(tester, 'Of Bob');
      expect(find.text('Own personal'), findsNothing);
      expect(find.text('Own team'), findsNothing);

      // New recordings would be own recordings, so they can not be added here
      final recordingRect = tester.getRect(find.text('Of Bob'));
      await tester.tapAt(Offset(recordingRect.left - 30, recordingRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.byType(RecordingDialog), findsNothing);
      await unmount(tester);
    });
  });
}
