import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/auth_provider.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthNotifier extends AuthNotifier {
  final AuthState initial;
  FakeAuthNotifier(this.initial);

  @override
  AuthState build() => initial;

  @override
  Future<void> logout() async {
    state = AuthState();
  }
}

void main() {
  testWidgets('Home screen renders timeline with drawer containing Home, Calendar, and Settings',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify home screen is rendered
    expect(find.text('Home'), findsOneWidget);

    // Verify hour markers exist
    expect(find.text('00:00'), findsWidgets);
    expect(find.text('12:00'), findsOneWidget);

    // Open drawer
    final ScaffoldState state = tester.firstState(find.byType(Scaffold));
    state.openDrawer();
    await tester.pumpAndSettle();

    // Drawer should have Home, Calendar, Projects, and Settings
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Projects'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    await db.close();
  });

  testWidgets('Home screen displays timeblock entries of current day and considers recurrence',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);
    final now = DateTime.now();
    final projId = await db.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));

    // 1. Today's non-recurring block
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Today Meeting'),
        date: normalizeDate(now),
        startTime: DateTime(now.year, now.month, now.day, 10, 0),
        endTime: DateTime(now.year, now.month, now.day, 11, 0),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
      ),
    );

    // 2. Daily recurring block created 3 days ago
    final threeDaysAgo = now.subtract(const Duration(days: 3));
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Daily Standup'),
        date: normalizeDate(threeDaysAgo),
        startTime: DateTime(threeDaysAgo.year, threeDaysAgo.month, threeDaysAgo.day, 9, 0),
        endTime: DateTime(threeDaysAgo.year, threeDaysAgo.month, threeDaysAgo.day, 9, 30),
        recurrence: recurrenceDaily,
        color: Colors.white,
        projectId: projId,
      ),
    );

    // 3. Weekly recurring block on same weekday created 7 days ago
    final oneWeekAgo = now.subtract(const Duration(days: 7));
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Weekly Review'),
        date: normalizeDate(oneWeekAgo),
        startTime: DateTime(oneWeekAgo.year, oneWeekAgo.month, oneWeekAgo.day, 14, 0),
        endTime: DateTime(oneWeekAgo.year, oneWeekAgo.month, oneWeekAgo.day, 15, 0),
        recurrence: recurrenceWeekly,
        color: Colors.white,
        projectId: projId,
      ),
    );

    // 4. Weekly recurring block for DIFFERENT weekday (e.g. yesterday + 7 days ago)
    final differentDay = now.subtract(const Duration(days: 6));
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Other Day Sync'),
        date: normalizeDate(differentDay),
        startTime: DateTime(differentDay.year, differentDay.month, differentDay.day, 16, 0),
        endTime: DateTime(differentDay.year, differentDay.month, differentDay.day, 17, 0),
        recurrence: recurrenceWeekly,
        color: Colors.white,
        projectId: projId,
      ),
    );

    // 5. Non-recurring block for tomorrow
    final tomorrow = now.add(const Duration(days: 1));
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Tomorrow Event'),
        date: normalizeDate(tomorrow),
        startTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 13, 0),
        endTime: DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 14, 0),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Check that today's blocks are rendered
    expect(find.text('Today Meeting'), findsOneWidget);
    expect(find.text('Daily Standup'), findsOneWidget);
    expect(find.text('Weekly Review'), findsOneWidget);

    // Check that other day blocks are NOT rendered
    expect(find.text('Other Day Sync'), findsNothing);
    expect(find.text('Tomorrow Event'), findsNothing);

    // Tap on a timeblock to open edit dialog
    // Create a timeblock at current hour so it is immediately visible at current scroll position
    final currentHour = now.hour;
    await db.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Immediate Block'),
        date: normalizeDate(now),
        startTime: DateTime(now.year, now.month, now.day, currentHour, 0),
        endTime: DateTime(now.year, now.month, now.day, currentHour, 30),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Immediate Block'), findsOneWidget);
    await tester.tap(find.text('Immediate Block'));
    await tester.pumpAndSettle();

    // Dialog should be displayed with block title
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('Immediate Block'), findsWidgets);

    await db.close();
  });

  testWidgets('Home screen scroll behavior allows manual scrolling and animates back on release',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    final scrollableFinder = find.byType(SingleChildScrollView);
    final initialOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    // Drag timeline by 300px
    await tester.drag(scrollableFinder, const Offset(0, -300));
    await tester.pump();

    final scrolledOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(scrolledOffset, isNot(equals(initialOffset)));

    // Wait for debounce and snapback animation
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final finalOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    // Should have smoothly scrolled back close to initial intended offset
    expect((finalOffset - initialOffset).abs(), lessThan(5.0));

    await db.close();
  });

  testWidgets('Home screen supports mouse pointer scrolling and mouse drag',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    final scrollableFinder = find.byType(SingleChildScrollView);
    final center = tester.getCenter(scrollableFinder);
    final initialOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;

    // Simulate mouse pointer scroll (mouse wheel)
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(center));
    await tester.sendEventToBinding(
      pointer.scroll(const Offset(0, 200)),
    );
    await tester.pump();

    final mouseScrolledOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(mouseScrolledOffset, isNot(equals(initialOffset)));

    // Wait for snapback
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final finalOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect((finalOffset - initialOffset).abs(), lessThan(5.0));

    // Simulate mouse drag
    await tester.drag(scrollableFinder, const Offset(0, -150), pointer: 2, kind: PointerDeviceKind.mouse);
    await tester.pump();

    final dragScrolledOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect(dragScrolledOffset, isNot(equals(initialOffset)));

    // Wait for snapback
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final dragFinalOffset = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .pixels;
    expect((dragFinalOffset - initialOffset).abs(), lessThan(5.0));

    await db.close();
  });

  testWidgets('Home screen displays overridden timeblock and omits recurring block on that day',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);
    final today = normalizeDate(DateTime.now());

    final projId = await db.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: 'Work',
        color: const Color(0xFF2196F3),
      ),
    );

    final dailyId = await db.timeblockDao.addTimeblock(
      title: 'Daily Original',
      date: today.subtract(const Duration(days: 2)),
      startTime: DateTime(today.year, today.month, today.day, 10, 0),
      endTime: DateTime(today.year, today.month, today.day, 11, 0),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: projId,
    );
    final dailyBlock = (await db.timeblockDao.getTimeblock(dailyId))!;

    await db.timeblockDao.addTimeblock(
      title: 'Today Exception',
      date: today,
      startTime: DateTime(today.year, today.month, today.day, 14, 0),
      endTime: DateTime(today.year, today.month, today.day, 15, 0),
      recurrence: recurrenceNone,
      color: Colors.green,
      projectId: projId,
      overrideFor: dailyBlock.syncIdHash,
      overrideDeletion: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Today Exception'), findsOneWidget);
    expect(find.text('Daily Original'), findsNothing);

    await db.close();
  });

  testWidgets('Home screen omits recurring timeblock when overrideDeletion is true',
      (tester) async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    final db = AppDatabase.forTesting(inMemory);
    final today = normalizeDate(DateTime.now());

    final projId = await db.projectDao.insertProject(
      ProjectsCompanion.insert(
        name: 'Work',
        color: const Color(0xFF2196F3),
      ),
    );

    final dailyId = await db.timeblockDao.addTimeblock(
      title: 'Daily Standup',
      date: today.subtract(const Duration(days: 2)),
      startTime: DateTime(today.year, today.month, today.day, 10, 0),
      endTime: DateTime(today.year, today.month, today.day, 11, 0),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: projId,
    );
    final dailyBlock = (await db.timeblockDao.getTimeblock(dailyId))!;

    await db.timeblockDao.addTimeblock(
      title: 'Daily Standup',
      date: today,
      startTime: DateTime(today.year, today.month, today.day, 10, 0),
      endTime: DateTime(today.year, today.month, today.day, 11, 0),
      recurrence: recurrenceNone,
      color: Colors.blue,
      projectId: projId,
      overrideFor: dailyBlock.syncIdHash,
      overrideDeletion: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Daily Standup'), findsNothing);

    await db.close();
  });
}
