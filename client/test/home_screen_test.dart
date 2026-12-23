import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:kalender/kalender.dart' show DayHeader, KalenderTheme, KalenderView, MultiDayBody, WeekNumber;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/widgets/center_timeline.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/widgets/recording_controls.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';
import 'package:time_squirrel_client/widgets/timeblock_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;
  /// The time all tests run at (a Wednesday), so the shown day and the running timeblock do not depend on the real time.
  /// The calendar opens scrolled to 11:00, and only builds the entries that are visible (until about 17:00)
  final now = DateTime(2026, 5, 13, 12, 15);
  final today = normalizeDate(now);

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: const Color(0xFF2196F3));
    // Most tests are about the recording tab, which the home screen then opens with
    await db.settingsDao.saveString(SettingsKey.homeTab, 'recording');
  });

  /// Selects the project [name] in the recording controls
  Future<void> selectProject(WidgetTester tester, String name) async {
    // The first one: the task list of the selected project has its own project selector
    await tester.tap(find.descendant(of: find.byType(RecordingControls), matching: find.byType(ProjectAutocompleteFormField)).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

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

  testScreen('Home screen starts with the planning tab by default and remembers the selected tab', at: now, (tester) async {
    await db.settingsDao.deleteKey(SettingsKey.homeTab);
    await pumpApp(tester, db: db);
    String? selectedTab() {
      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      final tab = tabBar.tabs[tabBar.controller!.index];
      return tester.widget<Text>(find.descendant(of: find.byWidget(tab), matching: find.byType(Text))).data;
    }
    expect(selectedTab(), 'Planning');
    expect(find.byType(RecordingControls), findsNothing);

    await tester.tap(find.widgetWithText(Tab, 'Recording'));
    await tester.pumpAndSettle();
    expect(await db.settingsDao.loadString(SettingsKey.homeTab), 'recording');

    // Opened again
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, db: db);
    expect(selectedTab(), 'Recording');
    expect(find.byType(RecordingControls), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, 'Planning'));
    await tester.pumpAndSettle();
    expect(await db.settingsDao.loadString(SettingsKey.homeTab), 'planning');
  });

  testScreen('Home screen with the recording tab shows the center timeline and has a drawer containing Home and Settings', at: now, (tester) async {
    await pumpApp(tester, db: db);

    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(CenterTimeline), findsOneWidget);
    expect(find.text('12:00'), findsOneWidget);
    // The current time marker
    expect(find.descendant(of: find.byType(CenterTimeIndicator), matching: find.text('12:15:00')), findsOneWidget);
    // The page buttons are in the header of the calendar, beside the date
    final date = tester.getRect(find.text(DateFormat.yMMMEd().format(today)));
    expect(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.arrow_left_rounded)), findsNothing);
    for (final icon in [Icons.arrow_left_rounded, Icons.arrow_right_rounded]) {
      expect(find.byIcon(icon), findsOneWidget);
      expect(tester.getCenter(find.byIcon(icon)).dy, moreOrLessEquals(date.center.dy, epsilon: 2));
    }
    expect(tester.getCenter(find.byIcon(Icons.arrow_left_rounded)).dx, lessThan(date.left));
    expect(tester.getCenter(find.byIcon(Icons.arrow_right_rounded)).dx, greaterThan(date.right));

    tester.firstState<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsWidgets);
    expect(find.text('Calendar'), findsNothing);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testScreen('One floating instance of the recording controls is shown in all views of the recording tab', at: now, (tester) async {
    await pumpApp(tester, db: db);

    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    expect(find.byType(CenterTimeline), findsOneWidget);
    expect(find.byType(RecordingControls), findsOneWidget);
    // At the bottom, so they can grow upwards
    final position = tester.getBottomLeft(find.byType(RecordingControls));
    expect(position.dy, tester.getBottomLeft(find.byType(KalenderView)).dy);

    // The project picked in the controls is kept in all views
    await selectProject(tester, 'Work');
    for (final view in ['Week', 'Month', 'Day']) {
      await tap(find.text(view));
      expect(find.byType(RecordingControls), findsOneWidget);
      expect(tester.getBottomLeft(find.byType(RecordingControls)), position);
      expect(find.descendant(of: find.byType(RecordingControls), matching: find.text('Work')), findsOneWidget);
    }

    // Hidden in the planning tab, but kept
    await tap(find.widgetWithText(Tab, 'Planning'));
    expect(find.byType(RecordingControls), findsNothing);
    await tap(find.widgetWithText(Tab, 'Recording'));
    expect(find.descendant(of: find.byType(RecordingControls), matching: find.text('Work')), findsOneWidget);
  });

  testScreen('The page buttons float in the top corners of the calendar in all views', at: now, (tester) async {
    await pumpApp(tester, db: db);
    final calendar = tester.getRect(find.byType(KalenderView));
    final previous = find.byTooltip('Previous');
    final next = find.byTooltip('Next');

    for (final view in ['Day', 'Week', 'Month']) {
      await tester.tap(find.text(view));
      await tester.pumpAndSettle();
      expect(previous, findsOneWidget);
      expect(next, findsOneWidget);
      // Not part of the calendar, so its labels are unchanged
      expect(find.descendant(of: find.byType(KalenderView), matching: previous), findsNothing);
      expect(tester.getRect(previous).topLeft - calendar.topLeft, const Offset(4, 4));
      expect(tester.getRect(next).topRight - calendar.topRight, const Offset(-4, 4));
    }

    // The week number is not shown, the button to the previous week floats there
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(find.byType(WeekNumber), findsNothing);
    // The header only has the day labels: the body starts right below them
    final dayLabelsBottom = tester.getRect(find.byType(DayHeader).first).bottom;
    expect(tester.getTopLeft(find.byType(MultiDayBody)).dy - dayLabelsBottom, lessThan(4));
  });

  group('Project of the recording controls', () {
    late String otherHashId;

    setUp(() async {
      otherHashId = await addTestProject(db, name: 'Other');
    });

    /// The project shown in the project field of the recording controls
    Finder projectField(String name) =>
        find.descendant(of: find.byType(RecordingControls), matching: find.text(name));

    Future<void> reopen(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await pumpApp(tester, db: db);
    }

    testScreen('is the one selected last, also after reopening', at: now, (tester) async {
      await pumpApp(tester, db: db);
      expect(projectField('Other'), findsNothing);

      await selectProject(tester, 'Other');
      expect(await db.settingsDao.loadString(SettingsKey.lastRecordingProject), otherHashId);

      await reopen(tester);
      expect(projectField('Other'), findsOneWidget);
    });
  });

  testScreen('Tapping the handle of the recording controls collapses them and they keep their state', at: now, (tester) async {
    await pumpApp(tester, db: db);
    await selectProject(tester, 'Work');
    final height = tester.getSize(find.byType(RecordingControls)).height;
    // The handle is at their top
    Future<void> tapHandle() async {
      await tester.tapAt(tester.getRect(find.byType(RecordingControls)).topCenter + const Offset(0, 10));
      await tester.pumpAndSettle();
    }

    await tapHandle();
    expect(find.byIcon(Icons.play_arrow).hitTestable(), findsNothing);
    // Only the handle is left
    expect(tester.getSize(find.byType(RecordingControls)).height, lessThan(30));

    await tapHandle();
    expect(find.byIcon(Icons.play_arrow).hitTestable(), findsOneWidget);
    expect(tester.getSize(find.byType(RecordingControls)).height, height);
    expect(find.descendant(of: find.byType(RecordingControls), matching: find.text('Work')), findsOneWidget);
  });

  testScreen('A button at the bottom right shows the collapsed recording controls again', at: now, (tester) async {
    await pumpApp(tester, db: db);
    final controls = find.byType(RecordingControls);
    final button = find.byType(FloatingActionButton);
    final height = tester.getSize(controls).height;
    expect(button, findsNothing);

    await tester.tapAt(tester.getRect(controls).topCenter + const Offset(0, 10));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    // Above the handle of the controls
    final calendar = tester.getRect(find.byType(KalenderView));
    expect(tester.getRect(button).right, calendar.right - 16);
    expect(tester.getRect(button).bottom, lessThanOrEqualTo(tester.getRect(controls).top));

    // Only in the recording tab
    await tester.tap(find.widgetWithText(Tab, 'Planning'));
    await tester.pumpAndSettle();
    expect(button, findsNothing);
    await tester.tap(find.widgetWithText(Tab, 'Recording'));
    await tester.pumpAndSettle();

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(button, findsNothing);
    expect(tester.getSize(controls).height, height);
  });

  testScreen('The recording controls move with the finger and snap when released', at: now, (tester) async {
    await pumpApp(tester, db: db);
    await selectProject(tester, 'Work');
    final controls = find.byType(RecordingControls);
    final top = tester.getRect(controls).top;
    final height = tester.getSize(controls).height;

    // Past the touch slop, they follow the finger
    final gesture = await tester.startGesture(tester.getCenter(find.byIcon(Icons.play_arrow)));
    await gesture.moveBy(const Offset(0, kTouchSlop + 1));
    await tester.pump();
    final dragTop = tester.getRect(controls).top;
    await gesture.moveBy(const Offset(0, 40));
    await tester.pump();
    expect(tester.getRect(controls).top, moreOrLessEquals(dragTop + 40, epsilon: 1));

    // Released slowly before half of the way, they snap back
    await tester.pump(const Duration(seconds: 1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(controls).top, top);

    // A fast swipe down collapses them, even a short one
    await tester.fling(find.byIcon(Icons.play_arrow), const Offset(0, 60), 1000);
    await tester.pumpAndSettle();
    expect(tester.getSize(controls).height, lessThan(30));

    // A slow drag up beyond half of the way expands them
    await tester.timedDrag(controls, Offset(0, -(height * 0.7 + kTouchSlop)), const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(tester.getSize(controls).height, height);
  });

  /// Tests that pulling the tasks of the recording controls down beyond their top moves the controls
  Future<void> testPullingTasks(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await db.taskDao.addTask(title: 'Task $i', projectHashId: projectHashId);
    }
    await pumpApp(tester, db: db);
    await selectProject(tester, 'Work');
    final controls = find.byType(RecordingControls);
    final top = tester.getRect(controls).top;
    final taskScrollView = find.ancestor(of: find.text('Task 0'), matching: find.byType(SingleChildScrollView)).first;
    final taskScrollable = find.descendant(of: taskScrollView, matching: find.byType(Scrollable)).first;
    double scrollOffset() => tester.state<ScrollableState>(taskScrollable).position.pixels;

    // Scrolled down, pulling down scrolls the tasks first
    await tester.drag(find.text('Task 1'), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(scrollOffset(), greaterThan(0));
    expect(tester.getRect(controls).top, top);
    final gesture = await tester.startGesture(tester.getCenter(find.text('Task 5')));
    await gesture.moveBy(const Offset(0, kTouchSlop + 1));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 20));
      await tester.pump();
    }
    // Then the controls follow the finger
    expect(scrollOffset(), moreOrLessEquals(0));
    expect(tester.getRect(controls).top, greaterThan(top + 20));
    // Moving back up moves the controls up before the tasks scroll again
    await gesture.moveBy(const Offset(0, -10));
    await tester.pump();
    expect(scrollOffset(), moreOrLessEquals(0));
    await tester.pump(const Duration(seconds: 1));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(controls).top, top);

    // A fast pull down collapses them
    await tester.fling(find.text('Task 1'), const Offset(0, 60), 1000);
    await tester.pumpAndSettle();
    expect(tester.getSize(controls).height, lessThan(30));
  }

  testScreen('Pulling the tasks of the recording controls down beyond their top moves the controls', at: now,
      testPullingTasks);

  testScreen('Pulling the bouncing tasks of the recording controls down beyond their top moves the controls', at: now,
      (tester) async {
    // Where the list of tasks has BouncingScrollPhysics
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await testPullingTasks(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testScreen('Only the tasks in the recording controls scroll', at: now, (tester) async {
    for (var i = 0; i < 20; i++) {
      await db.taskDao.addTask(title: 'Task $i', projectHashId: projectHashId);
    }
    await pumpApp(tester, db: db);
    await selectProject(tester, 'Work');

    // The scroll view around the tasks (the text fields have their own Scrollable)
    final taskScrollView = find.ancestor(of: find.text('Task 0'), matching: find.byType(SingleChildScrollView)).first;
    final taskScrollable = find.descendant(of: taskScrollView, matching: find.byType(Scrollable)).first;
    final taskArea = tester.getRect(taskScrollable);
    expect(taskArea.height, lessThanOrEqualTo(RecordingControls.taskListMaxHeight));
    // Below the visible part of the list
    expect(tester.getRect(find.text('Task 19')).top, greaterThan(taskArea.bottom));

    final playButton = tester.getRect(find.byIcon(Icons.play_arrow));
    await tester.scrollUntilVisible(find.text('Task 19'), 50, scrollable: taskScrollable);
    expect(tester.getRect(find.text('Task 19')).bottom, lessThanOrEqualTo(taskArea.bottom));
    expect(tester.getRect(find.byIcon(Icons.play_arrow)), playButton);
  });

  testScreen('The day view of the recording tab shows its date in one line above the calendar', at: now, (tester) async {
    await pumpApp(tester, db: db);

    final date = find.text(DateFormat.yMMMEd().format(today));
    expect(date, findsOneWidget);
    // A single line, centered over the center timeline
    expect(tester.getSize(date).height, lessThan(30));
    expect(tester.getCenter(date).dx, moreOrLessEquals(tester.getCenter(find.byType(CenterTimeline)).dx, epsilon: 1));
    // It replaces the header of the calendar, so there is no empty space below it
    expect(tester.getTopLeft(find.byType(MultiDayBody)).dy - tester.getBottomLeft(date).dy, lessThan(10));

    // Today has a round background like the day numbers of Kalender
    Decoration? backgroundOf(Finder label) =>
        tester.widget<Container>(find.ancestor(of: label, matching: find.byType(Container)).first).decoration;
    final todayBackground = backgroundOf(date) as ShapeDecoration;
    expect(todayBackground.shape, isA<StadiumBorder>());
    final kalenderTheme = KalenderTheme.of(tester.element(date)).dayNumberStyle!;
    expect(todayBackground.color, kalenderTheme.todayBackgroundColor);
    expect(tester.widget<Text>(date).style?.color, kalenderTheme.todayForegroundColor);

    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    final yesterday = find.text(DateFormat.yMMMEd().format(addDays(today, -1)));
    expect(yesterday, findsOneWidget);
    expect(backgroundOf(yesterday), isNull);
  });

  testScreen('The day view of the recording tab can show other days', at: now, (tester) async {
    await addBlock('Yesterday Meeting', addDays(today, -1), const TimeOfDay(hour: 12, minute: 0),
        const TimeOfDay(hour: 13, minute: 0));
    await pumpApp(tester, db: db);
    expect(find.text('Yesterday Meeting'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday Meeting'), findsOneWidget);
    // The recording controls stay
    expect(find.byType(RecordingControls), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday Meeting'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday Meeting'), findsOneWidget);

    // The button shows the day of today in its icon
    expect(find.descendant(of: find.byTooltip('Jump to Today'), matching: find.text('13')), findsOneWidget);
    await tester.tap(find.byTooltip('Jump to Today'));
    await tester.pumpAndSettle();
    expect(find.text('Yesterday Meeting'), findsNothing);
    expect(find.byType(CenterTimeIndicator), findsOneWidget);
  });

  testScreen('The day view of the recording tab shows timeblocks left and recordings right of the center timeline', at: now, (tester) async {
    await addBlock('Planned work', today, const TimeOfDay(hour: 11, minute: 0), const TimeOfDay(hour: 12, minute: 0));
    await db.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projectHashId,
      description: const Value('Tracked work'),
      date: today,
      startTime: const WallTime(hour: 11, minute: 0),
      endTime: const Value(WallTime(hour: 11, minute: 45)),
    ));
    await pumpApp(tester, db: db);

    final centerX = tester.getCenter(find.byType(CenterTimeline)).dx;
    expect(tester.getRect(find.text('Planned work')).right, lessThan(centerX - kCenterTimelineGap));
    expect(tester.getRect(find.text('Tracked work')).left, greaterThan(centerX + kCenterTimelineGap));

    // Timeblocks open the tasks of their project next to the center timeline
    await tester.tap(find.text('Planned work'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TaskList)), findsOneWidget);
    expect(find.byType(TimeblockDialog), findsNothing);
  });

  testScreen('Home screen displays timeblock entries of current day and considers recurrence', at: now, (tester) async {
    await addBlock('Today Meeting', today, const TimeOfDay(hour: 15, minute: 0), const TimeOfDay(hour: 16, minute: 0));
    await addBlock('Daily Standup', addDays(today, -3), const TimeOfDay(hour: 11, minute: 0),
        const TimeOfDay(hour: 12, minute: 0), recurrence: recurrenceDaily);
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
    await addBlock('Immediate Block', today, const TimeOfDay(hour: 12, minute: 0), const TimeOfDay(hour: 13, minute: 0));
    await tester.pumpAndSettle();

    // Only the Text of the calendar tile: the block is running, so its description is also prefilled in the text
    // field of the recording controls
    final timelineLabel = find.byWidgetPredicate((widget) => widget is Text && widget.data == 'Immediate Block');
    expect(timelineLabel, findsOneWidget);
    await tester.tap(timelineLabel);
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byType(BottomSheet), matching: find.byType(TaskList)), findsOneWidget);
    expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('Work')), findsOneWidget);
  });

  testScreen('Home screen displays overridden timeblock and omits recurring block on that day', at: now, (tester) async {
    final daily = await addBlock('Daily Original', addDays(today, -2), const TimeOfDay(hour: 13, minute: 0),
        const TimeOfDay(hour: 14, minute: 0), recurrence: recurrenceDaily);
    await addBlock('Today Exception', today, const TimeOfDay(hour: 14, minute: 0), const TimeOfDay(hour: 15, minute: 0),
        overrideFor: daily.syncIdHash);

    await pumpApp(tester, db: db);

    expect(find.text('Today Exception'), findsOneWidget);
    expect(find.text('Daily Original'), findsNothing);
  });

  testScreen('Home screen omits recurring timeblock on its exception dates', at: now, (tester) async {
    final daily = await addBlock('Daily Standup', addDays(today, -2), const TimeOfDay(hour: 13, minute: 0),
        const TimeOfDay(hour: 14, minute: 0), recurrence: recurrenceDaily);
    await db.timeblockDao.addExceptionDate(daily, today);

    await pumpApp(tester, db: db);

    expect(find.text('Daily Standup'), findsNothing);
    // Shown on the other days
    await tester.tap(find.byIcon(Icons.arrow_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Daily Standup'), findsOneWidget);
  });
}
