import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/premium_provider.dart';
import 'package:time_squirrel_client/screens/project_detail_screen.dart';
import 'package:time_squirrel_client/screens/statistics_screen.dart';

void main() {
  late AppDatabase database;
  late int projectId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    projectId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Squirrel Work', color: const Color(0xFF4CAF50)),
    );
    // Uses today, so the data is always part of the current week, month and year
    // (the start of the week may belong to the previous month or year)
    final day = normalizeDate(DateTime.now());
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectId: projectId,
      date: day,
      startTime: WallTime.fromDateTime(DateTime(day.year, day.month, day.day, 9)),
      endTime: Value(WallTime.fromDateTime(DateTime(day.year, day.month, day.day, 10, 30))),
    ));
    await database.timeblockDao.addTimeblock(
      description: 'Focus',
      date: day,
      startTime: TimeOfDay.fromDateTime(DateTime(day.year, day.month, day.day, 9)),
      endTime: TimeOfDay.fromDateTime(DateTime(day.year, day.month, day.day, 11)),
      recurrence: recurrenceNone,
      projectId: projectId,
    );
  });

  tearDown(() => database.close());

  Widget createTestWidget(Widget home) {
    return ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
        // Premium features would not react to user input otherwise
        premiumProvider.overrideWith((ref) => Stream.value(PremiumState.premium)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );
  }

  Future<void> disposeWidget(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('StatisticsScreen shows all tabs with the tracked time', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(createTestWidget(const StatisticsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Statistics'), findsOneWidget);
    expect(find.text('Time per project'), findsOneWidget);
    expect(find.text('Tracked time'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
    expect(find.text('01:30 h'), findsWidgets);
    expect(find.text('02:00 h'), findsWidgets);

    await tester.tap(find.text('Plan vs. Actual'));
    await tester.pumpAndSettle();
    expect(find.text('Planned vs. actual per project'), findsOneWidget);
    expect(find.text('Deviation per project'), findsOneWidget);
    expect(find.text('75 %'), findsWidgets);

    await tester.tap(find.text('Timesheet').first);
    await tester.pumpAndSettle();
    expect(find.text('Squirrel Work'), findsWidgets);
    expect(find.text('01:30'), findsWidgets);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CW '), findsWidgets);

    await disposeWidget(tester);
  });

  testWidgets('ProjectDetailScreen shows quick stats and tasks', (tester) async {
    await database.taskDao.addTask(title: 'Gather nuts', projectId: projectId);
    final taskId = await database.taskDao.addTask(title: 'Bury nuts', projectId: projectId);
    final task = (await database.taskDao.getAllTasks()).firstWhere((t) => t.id == taskId);
    await database.taskDao.setTaskDone(task, true);

    await tester.pumpWidget(createTestWidget(ProjectDetailScreen(projectId: projectId)));
    await tester.pumpAndSettle();

    expect(find.text('Squirrel Work'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('1 / 2 tasks'), findsOneWidget);
    expect(find.text('01:30 h'), findsWidgets);

    await disposeWidget(tester);
  });
}
