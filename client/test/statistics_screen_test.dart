import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:file_picker/file_picker.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/screens/project_detail_screen.dart';
import 'package:time_squirrel_client/screens/statistics_screen.dart';
import 'package:time_squirrel_client/screens/timesheets_screen.dart';

void main() {
  late AppDatabase database;
  late int projectId;
  late String projectSyncIdHash;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    projectId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Squirrel Work', color: const Color(0xFF4CAF50)),
    );
    projectSyncIdHash = (await database.projectDao.getProjectById(projectId))!.syncIdHash;
    // Uses today, so the data is always part of the current week, month and year
    // (the start of the week may belong to the previous month or year)
    final day = normalizeDate(DateTime.now());
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projectSyncIdHash,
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
      projectHashId: projectSyncIdHash,
    );
  });

  tearDown(() => database.close());

  Widget createTestWidget(Widget home) {
    return ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => database),
        // Premium features would not react to user input otherwise
        proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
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

    expect(find.text('Timesheet'), findsNothing);

    await disposeWidget(tester);
  });

  testWidgets('TimesheetsScreen shows hours, earnings, entries and rates', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final day = normalizeDate(DateTime.now());
    await database.settingsDao.saveString(SettingsKey.currency, '€');
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projectSyncIdHash,
      date: day,
      description: const Value('Invoice work'),
      startTime: WallTime.fromDateTime(DateTime(day.year, day.month, day.day, 11)),
      endTime: Value(WallTime.fromDateTime(DateTime(day.year, day.month, day.day, 12, 10))),
      paymentType: const Value(paymentTypeHourly),
      payment: const Value(60),
    ));

    await tester.pumpWidget(createTestWidget(const TimesheetsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Timesheets'), findsOneWidget);
    expect(find.text('Squirrel Work'), findsWidgets);
    expect(find.text('02:40'), findsWidgets);
    expect(find.text('€70'), findsWidgets);

    // Rounding up to 15 minutes bills 1:30 + 1:15
    await tester.tap(find.byKey(const ValueKey('roundingStep')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 min').last);
    await tester.pumpAndSettle();
    // The method button cycles from "to nearest" to "up" without opening the dropdown
    expect(find.byTooltip('Round: To nearest').hitTestable(), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('roundingMethod')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.byTooltip('Round: Up').hitTestable(), findsOneWidget);
    expect(find.text('No rounding').hitTestable(), findsNothing);
    expect(find.text('02:45'), findsWidgets);
    expect(find.text('€75'), findsWidgets);
    expect(await database.settingsDao.loadString(SettingsKey.timesheetRounding), '15:up');

    await tester.tap(find.text('Earnings'));
    await tester.pumpAndSettle();
    expect(find.text('Earnings per project'), findsOneWidget);

    await tester.tap(find.text('Entries'));
    await tester.pumpAndSettle();
    expect(find.text('Invoice work'), findsOneWidget);
    expect(find.text('No description'), findsOneWidget);
    expect(find.text('€60/h'), findsOneWidget);

    await tester.tap(find.text('Rates'));
    await tester.pumpAndSettle();
    expect(find.text('Effective rate per project'), findsOneWidget);

    final filePicker = _FakeFilePicker();
    final previousFilePicker = FilePickerPlatform.instance;
    FilePickerPlatform.instance = filePicker;
    addTearDown(() => FilePickerPlatform.instance = previousFilePicker);
    final messenger = ScaffoldMessenger.of(tester.element(find.byType(TimesheetsScreen)));

    await tester.tap(find.byTooltip('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export to CSV'));
    await tester.pumpAndSettle();
    expect(find.text('Timesheet saved'), findsOneWidget);
    expect(filePicker.fileName, matches(RegExp(r'^timesheet_rates_\d{4}-\d\d-\d\d_\d{4}-\d\d-\d\d\.csv$')));
    expect(filePicker.mimeType, 'text/csv');
    // UTF-8 with byte order mark
    expect(filePicker.bytes!.take(3), [0xEF, 0xBB, 0xBF]);
    final csv = utf8.decode(filePicker.bytes!.skip(3).toList());
    expect(csv, startsWith('Project,Tracked (h),Unpaid (h),Earned (€)'));
    expect(csv, contains('Squirrel Work,2.67,1.50,75,64.29,,28.13'));
    messenger.removeCurrentSnackBar();

    await tester.tap(find.byTooltip('Export'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export to PDF'));
    // Loading the fonts and building the PDF are real asynchronous work
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    expect(find.text('Timesheet saved'), findsOneWidget);
    expect(filePicker.fileName, endsWith('.pdf'));
    expect(filePicker.mimeType, 'application/pdf');
    expect(latin1.decode(filePicker.bytes!.take(5).toList()), '%PDF-');
    messenger.removeCurrentSnackBar();

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hours'));
    await tester.pumpAndSettle();
    expect(find.textContaining('CW '), findsWidgets);

    await disposeWidget(tester);
  });

  testWidgets('ProjectDetailScreen shows quick stats and tasks', (tester) async {
    await database.taskDao.addTask(title: 'Gather nuts', projectHashId: projectSyncIdHash);
    final taskId = await database.taskDao.addTask(title: 'Bury nuts', projectHashId: projectSyncIdHash);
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

/// Records the saved file instead of opening a dialog.
class _FakeFilePicker extends FilePickerPlatform {
  String? fileName;
  String? mimeType;
  Uint8List? bytes;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    this.fileName = fileName;
    this.mimeType = mimeType;
    this.bytes = bytes;
    return Uri.file('/tmp/$fileName');
  }
}
