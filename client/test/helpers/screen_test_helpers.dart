import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/welcome_dialog_provider.dart';
import 'package:time_squirrel_client/providers/server_services_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';
import 'package:time_squirrel_client/widgets/task_entry_row.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

export 'fake_server.dart';

import 'fake_server.dart';
export 'test_database.dart';

/// [testWidgets] for widgets that use the database: the widget tree is unmounted at the end, also if the test fails.
/// Otherwise the stream queries of drift stay open, and closing the database after the test waits forever.
///
/// With [at], the app (which reads the time with `clock.now()`) runs at that time instead of the real one.
/// The time moves on as the test advances the fake time (e.g. with `tester.pump(duration)`).
void testScreen(String description, Future<void> Function(WidgetTester tester) body, {bool? skip, DateTime? at}) {
  testWidgets(description, skip: skip, (tester) async {
    Future<void> run() async {
      try {
        await body(tester);
      }
      finally {
        await tester.pumpWidget(const SizedBox());
        // Drift leaves a timer behind when a stream query is cancelled
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    if (at == null) {
      return run();
    }
    final fakeStart = tester.binding.clock.now();
    await withClock(Clock(() => at.add(tester.binding.clock.now().difference(fakeStart))), run);
  });
}

/// Shows [screen] in a [MaterialApp] with [db], [syncService] and further [overrides], and waits until it settled.
/// With [premium], the premium features are unlocked (they would not react to user input otherwise).
Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  required AppDatabase db,
  SyncService? syncService,
  bool premium = false,
  List<Override> overrides = const [],
  ThemeData? theme,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => db),
        // Read from the platform otherwise, which does not answer in tests
        deviceNameProvider.overrideWithValue(testDeviceName),
        if (syncService != null) ...[
          syncServiceProvider.overrideWith((ref) => syncService),
          // The other services send their requests to the same (fake) server
          serverClientProvider.overrideWith((ref) => syncService.server),
        ],
        if (premium) proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
        ...overrides,
      ],
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Starts the whole app (which opens the home screen) with [db], [syncService] and further [overrides], and waits until
/// it settled. The dialog that the trial ended is only shown with [showTrialEndedDialog] (a database with entries
/// counts as an installation from before the trial, so the trial would have ended). The welcome dialog is only shown
/// with [showWelcomeDialog].
Future<void> pumpApp(
  WidgetTester tester, {
  required AppDatabase db,
  SyncService? syncService,
  List<Override> overrides = const [],
  bool showTrialEndedDialog = false,
  bool showWelcomeDialog = false,
}) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      AppDatabase.provider.overrideWith((ref) => db),
      deviceNameProvider.overrideWithValue(testDeviceName),
      if (syncService != null) ...[
        syncServiceProvider.overrideWith((ref) => syncService),
        serverClientProvider.overrideWith((ref) => syncService.server),
      ],
      if (!showTrialEndedDialog) trialEndedDialogProvider.overrideWith((ref) async => false),
      if (!showWelcomeDialog) welcomeDialogProvider.overrideWith((ref) async => false),
      ...overrides,
    ],
    child: const MyApp(),
  ));
  await tester.pumpAndSettle();
}

/// Sets the size of the screen (in logical pixels) for the current test
void setScreenSize(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Lets a dialog open or close while a progress indicator (which prevents pumpAndSettle) is shown
Future<void> pumpDialog(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

/// The row of the task [title] in a [TaskList]
Finder findTaskRow(String title) => find.widgetWithText(TaskEntryRow, title);

/// The text fields of the empty lines of a [TaskList] that add a new task
Finder findNewTaskLine() => find.descendant(
      of: find.byWidgetPredicate((widget) => widget is TaskEntryRow && widget.task == null),
      matching: find.byType(TextField),
    );

/// Opens the dialog of the task [title] with the button in its row of the [TaskList]
Future<void> openTaskDialog(WidgetTester tester, String title) async {
  await tester.tap(find.descendant(of: findTaskRow(title).first, matching: find.byTooltip('More options')));
  await tester.pumpAndSettle();
}

/// Opens the dialog for adding a task to the project of the shown [TaskList] (like the home screen widget does)
Future<void> openNewTaskDialog(WidgetTester tester) async {
  final list = find.byType(TaskList);
  TaskDialog.show(tester.element(list), projectHashId: tester.widget<TaskList>(list).projectHashId);
  await tester.pumpAndSettle();
}
