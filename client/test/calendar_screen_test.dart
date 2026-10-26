import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/screens/calendar_screen.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';
import 'package:time_squirrel_client/widgets/project_dropdown_form_field.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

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
    expect(find.text('Add Timeblock'), findsOneWidget);
    expect(find.byIcon(Icons.today), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);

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

    // Tap Add Timeblock floating action button
    await tester.tap(find.text('Add Timeblock'));
    await tester.pumpAndSettle();

    expect(find.text('Add Timeblock'), findsWidgets);
    expect(find.byType(TimeblockDialog), findsOneWidget);

    // Select the add new project entry of the project dropdown
    await tester.tap(find.byType(ProjectDropdownFormField));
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
    expect(blocks.first.title, 'Sprint Retrospective');
    expect(blocks.first.projectId, isNotNull);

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

    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: 'Work',
        color: const Color(0xFF2196F3),
      ),
    );

    final today = DateTime.now();
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Original Block'),
        date: DateTime(today.year, today.month, today.day),
        startTime: DateTime(today.year, today.month, today.day, 10, 0),
        endTime: DateTime(today.year, today.month, today.day, 11, 0),
        projectId: projId,
        recurrence: recurrenceNone,
        color: Colors.white,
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

    // Expand additional options
    await tester.tap(find.text('Additional Options'));
    await tester.pumpAndSettle();

    // Modify title override
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Override Title'),
      'Modified Block',
    );
    await tester.pumpAndSettle();

    // Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    // Ensure we are viewing today's week
    await tester.tap(find.byIcon(Icons.today));
    await tester.pumpAndSettle();

    expect(find.text('Modified Block'), findsOneWidget);
    var blocks = await database.timeblockDao.getAllTimeblocks();
    expect(blocks.first.title, 'Modified Block');

    // Open again to delete
    await tester.tap(find.text('Modified Block'));
    await tester.pumpAndSettle();

    // Tap Delete button in dialog
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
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

    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final today = DateTime.parse('2026-06-23T02:00:00Z'); //2026-10-25 is a daylight savings event
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Daily Meeting'),
        date: DateTime(today.year, today.month, today.day),
        startTime: DateTime(today.year, today.month, today.day, 10, 0),
        endTime: DateTime(today.year, today.month, today.day, 11, 0),
        recurrence: recurrenceDaily,
        color: Colors.white,
        projectId: projId,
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

  testWidgets('Can swipe between days in Day view', (tester) async {
    tester.view.physicalSize = const Size(1000, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final today = DateTime.now();
    final tomorrow = today.add(const Duration(days: 1));

    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Tomorrow Only Task'),
        date: DateTime(tomorrow.year, tomorrow.month, tomorrow.day),
        startTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 0),
        endTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 15, 0),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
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

    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    final today = DateTime.now();
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Resizable Task'),
        date: DateTime(today.year, today.month, today.day),
        startTime: DateTime(today.year, today.month, today.day, 10, 0),
        endTime: DateTime(today.year, today.month, today.day, 11, 0),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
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
}
