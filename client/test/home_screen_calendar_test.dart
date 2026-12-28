import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/gestures.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter_material show Theme;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalender/kalender.dart' show KalenderView, MonthBody, MultiDayBody, MultiDayPortalOverlayButton;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/first_day_of_week_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/first_day_of_week_provider.dart';
import 'package:time_squirrel_client/screens/home_screen.dart';
import 'package:time_squirrel_client/theme.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/widgets/center_timeline.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';
import 'package:time_squirrel_client/widgets/recording_dialog.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  /// The time the tests run at unless they set another one (a Wednesday), so they do not depend on the real time.
  /// The calendar opens scrolled to the hour before it
  final now = DateTime(2026, 5, 13, 10);
  final today = normalizeDate(now);

  setUp(() {
    db = createTestDatabase();
  });

  /// Shows the calendar of [member] (the own calendar if null) on a screen of [size].
  /// Like the calendar of a member, the own calendar is shown in the planning tab, with the week view on wide screens
  Future<void> pumpCalendar(
    WidgetTester tester, {
    TeamMember? member,
    Size size = const Size(1000, 1200),
    ThemeData? theme,
  }) async {
    setScreenSize(tester, size);
    await pumpScreen(tester, HomeScreen(member: member), db: db, theme: theme);
    if (member == null) {
      await tester.tap(find.widgetWithText(Tab, 'Planning'));
      await tester.pumpAndSettle();
      if (size.width >= 600) {
        await tester.tap(find.text('Week'));
        await tester.pumpAndSettle();
      }
    }
  }

  /// Adds a timeblock on [date] from [start] to [end] and returns its id
  Future<int> addBlock(
    String projectHashId,
    DateTime date,
    TimeOfDay start,
    TimeOfDay end, {
    String? description,
    String recurrence = recurrenceNone,
  }) {
    return db.timeblockDao.addTimeblock(
      description: description,
      date: date,
      startTime: start,
      endTime: end,
      recurrence: recurrence,
      projectHashId: projectHashId,
    );
  }

  /// Adds a finished recording on [date] from [start] to [end] and returns its id
  Future<int> addRecording(String projectHashId, DateTime date, WallTime start, WallTime end, {String? description}) {
    return db.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projectHashId,
      description: Value(description),
      date: date,
      startTime: start,
      endTime: Value(end),
    ));
  }

  /// Selects the project [name] in the project field of the open dialog
  Future<void> selectProject(WidgetTester tester, String name) async {
    // Not the project field of the recording controls below the calendar
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.byType(ProjectAutocompleteFormField)));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  /// The scrollable of the day and week views
  final dayScrollable =
      find.descendant(of: find.byKey(const PageStorageKey('dayScrollView')), matching: find.byType(Scrollable)).first;

  ScrollPosition dayScrollPosition(WidgetTester tester) => tester.state<ScrollableState>(dayScrollable).position;

  Future<void> scrollTo(WidgetTester tester, Finder finder, {double delta = 50, Finder? scrollable}) =>
      tester.scrollUntilVisible(finder, delta,
          scrollable: scrollable ?? dayScrollable);

  testScreen('Calendar screen renders with kalender week view and timeline', at: now, (tester) async {
    await pumpCalendar(tester);

    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byTooltip('Jump to Today'), findsOneWidget);
    expect(find.text('Day'), findsOneWidget);
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
  });

  testScreen('The week and month views start with the first day of the week chosen in the settings', at: now, (tester) async {
    // The first day of the week is changed in the date symbols of intl, which are shared by all tests
    addTearDown(() => const FirstDayOfWeekMaterialLocalizationsDelegate(null).load(const Locale('en', 'US')));
    await db.settingsDao.saveInt(SettingsKey.firstDayOfWeek, DateTime.wednesday);
    setScreenSize(tester, const Size(1000, 1200));
    // The whole app, because it applies the setting
    await pumpApp(tester, db: db);

    int shownFirstDay() => tester
        .widget<KalenderView>(find.byType(KalenderView))
        .kalenderController
        .visibleDateTimeRange
        .value
        .start
        .weekday;

    for (final view in ['Week', 'Month']) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
      expect(shownFirstDay(), DateTime.wednesday, reason: view);
    }

    // The calendar follows when the setting changes
    final container = ProviderScope.containerOf(tester.element(find.byType(HomeScreen)));
    await container.read(firstDayOfWeekProvider.notifier).set(DateTime.saturday);
    await tester.pumpAndSettle();
    expect(shownFirstDay(), DateTime.saturday);
  });

  // With the scroll physics of iOS and macOS, that would let the calendar move past its end
  final iosTheme = ThemeData(platform: TargetPlatform.iOS);

  testScreen('The calendar follows the current time until midnight',
      at: today.add(const Duration(hours: 23, minutes: 50)), (tester) async {
    await pumpCalendar(tester, size: const Size(400, 640), theme: iosTheme);
    final position = dayScrollPosition(tester);
    expect(position.pixels, 22 * 60 + 50);

    var previous = position.pixels;
    position.addListener(() {
      expect(position.pixels, inInclusiveRange(previous, position.maxScrollExtent));
      previous = position.pixels;
    });
    // In steps that are short enough to see the scroll animation
    for (var i = 0; i < 5 * 60 * 20 + 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(position.pixels, 22 * 60 + 55);
    // One hour before midnight is the last time that can be at the top
    expect(position.maxScrollExtent, 23 * 60);
  });

  testScreen('The calendar does not follow the current time after scrolling away',
      at: today.add(const Duration(hours: 17)), (tester) async {
    await pumpCalendar(tester, size: const Size(400, 640));
    final position = dayScrollPosition(tester);
    position.jumpTo(8 * 60);
    await tester.pump(const Duration(minutes: 2));
    await tester.pumpAndSettle();
    expect(position.pixels, 8 * 60);

    await tester.tap(find.byTooltip('Jump to Today'));
    await tester.pumpAndSettle();
    expect(position.pixels, closeTo(16 * 60 + 2, 1));
  });

  testScreen('The scroll position is kept when switching the view', at: today.add(const Duration(hours: 12)),
      (tester) async {
    await pumpCalendar(tester);
    dayScrollPosition(tester).jumpTo(300);
    for (final view in ['Day', 'Month', 'Week']) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
    }
    expect(dayScrollPosition(tester).pixels, 300);
  });

  testScreen('Dragging a timeblock to the edges scrolls the calendar', at: today.add(const Duration(hours: 10)),
      (tester) async {
    final projectHashId = await addTestProject(db);
    final id = await addBlock(projectHashId, today, const TimeOfDay(hour: 10, minute: 0),
        const TimeOfDay(hour: 11, minute: 0), description: 'Dragged Task');
    await pumpCalendar(tester, size: const Size(400, 640), theme: iosTheme);
    final position = dayScrollPosition(tester);
    final view = tester.getRect(find.byKey(const PageStorageKey('dayScrollView')));
    final start = position.pixels;

    final gesture = await tester.startGesture(tester.getCenter(find.text('Dragged Task')));
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveTo(Offset(view.center.dx, view.center.dy));
    await tester.pump();
    await gesture.moveTo(Offset(view.center.dx, view.bottom - 5));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 300));
    final scrolled = position.pixels;
    expect(scrolled, closeTo(start + view.height / 2.5, 1));

    // Away from the edge, it stops
    await gesture.moveTo(view.center);
    await tester.pump(const Duration(seconds: 2));
    expect(position.pixels, scrolled);

    await gesture.moveTo(Offset(view.center.dx, view.top + 5));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 300));
    expect(position.pixels, closeTo(start, 1));

    // It is dropped at the time under the cursor
    await gesture.moveTo(view.center);
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final block = await (db.select(db.timeblocks)..where((t) => t.id.equals(id))).getSingle();
    final dropped = block.startTime.hour * 60 + block.startTime.minute;
    expect(dropped, closeTo(position.pixels + view.height / 2, 60));
    expect(dropped, isNot(10 * 60));
  });

  testScreen('Kalender uses the dark app theme', at: now, (tester) async {
    final appTheme = buildAppTheme(Brightness.dark);
    await pumpCalendar(tester, theme: appTheme);

    // Kalender reads the theme of flutter/material, not the one of material_ui
    final kalenderTheme = flutter_material.Theme.of(tester.element(find.byType(KalenderView)));
    expect(kalenderTheme.brightness, Brightness.dark);
    expect(kalenderTheme.colorScheme.onSurface, appTheme.colorScheme.onSurface);
    expect(kalenderTheme.textTheme.labelMedium?.color, appTheme.textTheme.labelMedium?.color);
  });

  testScreen('Small screens select the calendar view from a drop down', at: now, (tester) async {
    await pumpCalendar(tester, size: const Size(400, 800));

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
  });

  testScreen('Can toggle between Day view and Week view and swipe days in Day view', at: now, (tester) async {
    await pumpCalendar(tester);

    for (final view in ['Day', 'Week', 'Day']) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
    }

    // Next day and back
    await tester.fling(find.byType(HomeScreen), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    await tester.fling(find.byType(HomeScreen), const Offset(300, 0), 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testScreen('Can add a timeblock via dialog and display it on Calendar', at: now, (tester) async {
    await pumpCalendar(tester);

    // Tap an empty slot in the calendar to open the add dialog
    await tester.tap(find.byWidgetPredicate((widget) => widget.runtimeType.toString() == 'DayDraggable').first);
    await tester.pumpAndSettle();
    expect(find.text('Add Timeblock'), findsWidgets);
    expect(find.byType(TimeblockDialog), findsOneWidget);

    await selectProject(tester, 'Add new project...');
    await tester.enterText(find.widgetWithText(TextFormField, 'Project Name'), 'Sprint Retrospective');
    await tester.pumpAndSettle();
    // The Add button of the project dialog is the topmost one
    await tester.tap(find.widgetWithText(FilledButton, 'Add').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();

    final block = (await db.timeblockDao.getAllTimeblocks()).single;
    expect(block.projectHashId, isNotNull);
    await scrollTo(tester, find.text('Sprint Retrospective'));
    expect(find.text('Sprint Retrospective'), findsOneWidget);
  });

  testScreen('Can edit and delete a timeblock from Calendar', at: now, (tester) async {
    final projectHashId = await addTestProject(db, name: 'Work', color: const Color(0xFF2196F3));
    await addBlock(projectHashId, today, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0),
        description: 'Original Block');
    await pumpCalendar(tester);

    await scrollTo(tester, find.text('Original Block'));
    await tester.tap(find.text('Original Block'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Timeblock'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Description'), 'Modified Block');
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();

    // Ensure we are viewing today's week
    await tester.tap(find.byTooltip('Jump to Today'));
    await tester.pumpAndSettle();
    expect(find.text('Modified Block'), findsOneWidget);
    expect((await db.timeblockDao.getAllTimeblocks()).single.description, 'Modified Block');

    await tester.tap(find.text('Modified Block'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete));
    await tester.pumpAndSettle();
    // The Delete button of the confirmation dialog is the topmost one
    await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
    await tester.pumpAndSettle();

    expect(await db.timeblockDao.getAllTimeblocks(), isEmpty);
    expect(find.text('Modified Block'), findsNothing);
  });

  testScreen('Daily recurring timeblock displays on calendar', at: now, (tester) async {
    final projectHashId = await addTestProject(db);
    final start = addDays(today, -21);
    await addBlock(projectHashId, start, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0),
        description: 'Daily Meeting', recurrence: recurrenceDaily);
    await pumpCalendar(tester);

    // The week view shows it on several days
    expect(find.text('Daily Meeting'), findsWidgets);

    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Daily Meeting'));
    expect(find.text('Daily Meeting'), findsOneWidget);
  });

  group('Month view', () {
    testScreen('shows timeblocks, but only recordings in the recordings tab', at: now, (tester) async {
      final meeting = await addTestProject(db, name: 'Meeting', color: const Color(0xFF2196F3));
      final development = await addTestProject(db, name: 'Development');
      await addBlock(meeting, today, const TimeOfDay(hour: 0, minute: 0), const TimeOfDay(hour: 1, minute: 0));
      await addRecording(development, today, const WallTime(hour: 0, minute: 0), const WallTime(hour: 0, minute: 30));
      await pumpCalendar(tester);

      Future<void> tapText(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      Future<void> tapTab(String text) async {
        await tester.tap(find.widgetWithText(Tab, text));
        await tester.pumpAndSettle();
      }

      await tapText('Month');
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('Development'), findsNothing);

      await tapTab('Recording');
      expect(find.text('Meeting'), findsNothing);
      expect(find.text('Development'), findsOneWidget);

      // Timeblocks are shown in the background again in the week view
      await tapText('Week');
      expect(find.text('Meeting'), findsOneWidget);

      await tapText('Month');
      expect(find.text('Meeting'), findsNothing);

      await tapTab('Planning');
      expect(find.text('Meeting'), findsOneWidget);
      expect(find.text('Development'), findsNothing);
    });

    testScreen('shows titles and opens the overflow of a full day', at: now, (tester) async {
      final projectHashId = await addTestProject(db, name: 'Meeting', color: const Color(0xFF2196F3));
      const entryCount = 15;
      for (var hour = 0; hour < entryCount; hour++) {
        await addBlock(projectHashId, today, TimeOfDay(hour: hour, minute: 0), TimeOfDay(hour: hour, minute: 30),
            description: 'Description $hour');
      }
      await pumpCalendar(tester);
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();

      // The description does not squeeze the title out of the small month tiles
      final titles = find.text('Meeting');
      expect(titles, findsWidgets);
      expect(tester.getSize(titles.first).height, greaterThan(10));

      // The button for the hidden entries needs a Material from flutter/material
      expect(tester.takeException(), isNull);
      final overflowButton = find.byType(MultiDayPortalOverlayButton);
      expect(overflowButton, findsOneWidget);
      // No ensureVisible: it scrolls the PageView of the month view to the next month
      await tester.tap(overflowButton);
      await tester.pumpAndSettle();
      expect(find.text('Meeting').evaluate().length, greaterThan(entryCount));
    });
  });

  group('Recordings tab', () {
    /// A Wednesday, so its whole day lies within the shown week, whatever the first day of the week is.
    /// The own recordings are shown in the week view, as the day view is the timeline of [HomeScreen]
    final fixedNow = DateTime(2026, 5, 13, 12, 15);
    final fixedToday = normalizeDate(fixedNow);

    testScreen('shows timeblocks in the background and opens recordings', at: fixedNow, (tester) async {
      // On the left of the week, where the floating recording controls do not cover it
      final monday = addDays(fixedToday, -2);
      final projectHashId = await addTestProject(db);
      await addBlock(projectHashId, monday, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 12, minute: 0),
          description: 'Planned work');
      await addRecording(projectHashId, monday, const WallTime(hour: 10, minute: 15), const WallTime(hour: 11, minute: 30),
          description: 'Tracked work');
      await pumpCalendar(tester);

      // The timeblocks tab does not show recordings
      expect(find.text('Tracked work'), findsNothing);

      await tester.tap(find.widgetWithText(Tab, 'Recording'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Tracked work'));
      // The timeblock is only shown faintly with its project name, the recording with all its details
      expect(find.text('Planned work'), findsNothing);
      expect(find.text('Development'), findsNWidgets(2));

      await tester.tap(find.text('Tracked work'));
      await tester.pumpAndSettle();
      expect(find.byType(RecordingDialog), findsOneWidget);
      expect(find.byType(TimeblockDialog), findsNothing);
    });

    testScreen('tapping besides a recording adds a new recording', at: fixedNow, (tester) async {
      final projectHashId = await addTestProject(db);
      await addBlock(projectHashId, fixedToday, const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 11, minute: 0));
      await addRecording(projectHashId, fixedToday, const WallTime(hour: 9, minute: 0), const WallTime(hour: 10, minute: 0),
          description: 'Tracked work');
      await pumpCalendar(tester);
      await tester.tap(find.widgetWithText(Tab, 'Recording'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Tracked work'), delta: -50);

      // Tap the faint timeblock to the left of the recording
      final recordingRect = tester.getRect(find.text('Tracked work'));
      await tester.tapAt(Offset(recordingRect.left - 30, recordingRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.text('Add Recording'), findsOneWidget);
      expect(find.byType(TimeblockDialog), findsNothing);

      await selectProject(tester, 'Development');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      expect(find.byType(RecordingDialog), findsNothing);
      final recordings = await db.recordingDao.getAllRecordings();
      expect(recordings, hasLength(2));
      final added = recordings.firstWhere((recording) => recording.description == null);
      expect(added.projectHashId, projectHashId);
      expect(added.date, fixedToday);
      expect(added.startTime.hour, 9);
      expect(added.endTime, isNotNull);
    });

    testScreen('only recordings can be moved and resized in it', at: fixedNow, (tester) async {
      final projectHashId = await addTestProject(db);
      final timeblockId =
          await addBlock(projectHashId, fixedToday, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 12, minute: 0));
      final recordingId = await addRecording(
          projectHashId, fixedToday, const WallTime(hour: 10, minute: 0), const WallTime(hour: 11, minute: 0),
          description: 'Tracked work');
      final timeblockDraggable = find.byKey(Key(
          'DayEventTile-RescheduleDraggable-${timeblockId}_${fixedToday.year}_${fixedToday.month}_${fixedToday.day}'));
      final recordingDraggable = find.byKey(Key('DayEventTile-RescheduleDraggable-recording_$recordingId'));

      await pumpCalendar(tester);
      await scrollTo(tester, find.text('Development'));

      // In the timeblocks tab, the timeblock is movable
      expect(timeblockDraggable, findsOneWidget);
      expect(recordingDraggable, findsNothing);

      await tester.tap(find.widgetWithText(Tab, 'Recording'));
      await tester.pumpAndSettle();
      expect(timeblockDraggable, findsNothing);
      expect(recordingDraggable, findsOneWidget);

      await tester.tap(find.widgetWithText(Tab, 'Planning'));
      await tester.pumpAndSettle();
      expect(timeblockDraggable, findsOneWidget);
      expect(recordingDraggable, findsNothing);
    });
  });

  testScreen('Can swipe between days in Day view', at: now, (tester) async {
    final projectHashId = await addTestProject(db);
    await addBlock(projectHashId, addDays(today, 1), const TimeOfDay(hour: 14, minute: 0),
        const TimeOfDay(hour: 15, minute: 0), description: 'Tomorrow Only Task');
    await pumpCalendar(tester);
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow Only Task'), findsNothing);

    // To tomorrow
    await tester.fling(find.byType(HomeScreen), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Tomorrow Only Task'));
    expect(find.text('Tomorrow Only Task'), findsOneWidget);

    // Back to today
    await tester.fling(find.byType(HomeScreen), const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow Only Task'), findsNothing);
  });

  testScreen('Can swipe between days in the empty space below the day', at: today.add(const Duration(hours: 22)), (tester) async {
    final projectHashId = await addTestProject(db);
    await addBlock(projectHashId, addDays(today, 1), const TimeOfDay(hour: 22, minute: 0),
        const TimeOfDay(hour: 23, minute: 0), description: 'Tomorrow Only Task');
    await pumpCalendar(tester);
    await tester.tap(find.text('Day'));
    await tester.pumpAndSettle();
    final belowDay = tester.getBottomLeft(find.byType(MultiDayBody)) + const Offset(600, 200);
    expect(belowDay.dy, lessThan(1200));

    await tester.flingFrom(belowDay, const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow Only Task'), findsOneWidget);

    await tester.flingFrom(belowDay, const Offset(400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow Only Task'), findsNothing);
  });

  testScreen('Hovering a timeblock with the mouse shows its resize handles', at: now, (tester) async {
    final projectHashId = await addTestProject(db);
    await addBlock(projectHashId, today, const TimeOfDay(hour: 10, minute: 0), const TimeOfDay(hour: 11, minute: 0),
        description: 'Resizable Task');
    await pumpCalendar(tester);

    // Ensure we are viewing today's week
    await tester.tap(find.byTooltip('Jump to Today'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Resizable Task'));
    expect(find.text('Resizable Task'), findsOneWidget);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text('Resizable Task')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byWidgetPredicate((widget) => widget.runtimeType.toString() == 'ResizeHandleWidget'), findsWidgets);
    expect(find.text('Resizable Task'), findsOneWidget);
  });

  group('recordings of team members', () {
    const ownUserId = 1;
    const bob = TeamMember(userId: 7, userLabel: 'Bob');

    /// Adds a one hour recording from [hour] on that was created by [userId]
    Future<void> addMemberRecording(String projectHashId, String description, int hour, {int? userId}) async {
      final id = await addRecording(
          projectHashId, today, WallTime(hour: hour, minute: 0), WallTime(hour: hour + 1, minute: 0),
          description: description);
      await (db.update(db.recordings)..where((r) => r.id.equals(id))).write(RecordingsCompanion(userId: Value(userId)));
    }

    setUp(() async {
      await db.syncStates.saveConnection(url: 'http://testserver.com', userId: ownUserId, token: 'token');
      final personal = await addTestProject(db, name: 'Personal');
      final team = await addTestProject(db, name: 'Team', color: const Color(0xFF2196F3), isTeam: true);
      await addMemberRecording(personal, 'Own personal', 9);
      await addMemberRecording(team, 'Of Bob', 10, userId: bob.userId);
      await addMemberRecording(team, 'Own team', 11, userId: ownUserId);
      await addBlock(team, today, const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 13, minute: 0),
          description: 'Planned by Bob');
    });

    /// Shows the day view of the calendar of [member]
    Future<void> pumpDayView(WidgetTester tester, {TeamMember? member}) async {
      await pumpCalendar(tester, member: member);
      await tester.tap(find.text('Day'));
      await tester.pumpAndSettle();
    }

    Future<void> showRecordingsAt(WidgetTester tester, String description) async {
      await tester.tap(find.widgetWithText(Tab, 'Recording'));
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text(description));
    }

    test('only the recordings of the own user are own recordings', () async {
      final own = await db.recordingDao.watchOwnRecordings(ownUserId).first;
      expect(own.map((r) => r.description), unorderedEquals(['Own personal', 'Own team']));
      final ofBob = await db.recordingDao.watchRecordingsOfMember(bob.userId).first;
      expect(ofBob.map((r) => r.description), ['Of Bob']);
      // Without sync, there are no recordings of others (team recordings without user are own recordings as well)
      expect((await db.recordingDao.watchOwnRecordings(null).first).map((r) => r.description), ['Own personal']);
    });

    testScreen('the own calendar only shows own recordings', at: now, (tester) async {
      await pumpDayView(tester);
      await showRecordingsAt(tester, 'Own personal');
      expect(find.byType(CenterTimeline), findsOneWidget);
      await scrollTo(tester, find.text('Own team'));
      expect(find.text('Own personal'), findsOneWidget);
      expect(find.text('Of Bob'), findsNothing);
      expect(find.byType(DrawerButton), findsOneWidget);
    });

    testScreen('the calendar of a member shows all timeblocks and the recordings of the member', at: now, (tester) async {
      await pumpDayView(tester, member: bob);
      expect(find.widgetWithText(AppBar, 'Bob'), findsOneWidget);
      expect(find.byType(DrawerButton), findsNothing);
      await scrollTo(tester, find.text('Planned by Bob'));

      await showRecordingsAt(tester, 'Of Bob');
      expect(find.text('Own personal'), findsNothing);
      expect(find.text('Own team'), findsNothing);

      // New recordings would be own recordings, so they can not be added here
      final recordingRect = tester.getRect(find.text('Of Bob'));
      await tester.tapAt(Offset(recordingRect.left - 30, recordingRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.byType(RecordingDialog), findsNothing);
    });
  });
}
