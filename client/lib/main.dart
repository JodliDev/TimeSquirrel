import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:stack_trace/stack_trace.dart';
import 'package:go_router/go_router.dart';
import 'package:time_squirrel_client/floating_notification/mobile/mobile_notifications.dart';
import 'package:time_squirrel_client/providers/calendar_time_request_provider.dart';
import 'package:time_squirrel_client/providers/first_day_of_week_provider.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/recordings_provider.dart';
import 'package:time_squirrel_client/providers/startup_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/providers/welcome_dialog_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';

import 'background_sync/background_sync.dart';
import 'floating_notification/desktop/desktop_windows.dart';
import 'home_widgets/add_task_app.dart';
import 'home_widgets/home_widget_service.dart';
import 'share_link/share.dart';
import 'share_link/shared_link_app.dart';
import 'screens/home_screen.dart';
import 'screens/projects_screen.dart';
import 'screens/project_detail_screen.dart';
import 'screens/statistics_screen.dart';
import 'screens/timesheets_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/server_sync_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/tasks_screen.dart';
import 'screens/team_screen.dart';
import 'database/database.dart';
import 'widgets/assigned_tasks_dialog.dart';
import 'widgets/trial_ended_dialog.dart';
import 'widgets/welcome_dialog.dart';
import 'widgets/sync_indicator.dart';
import 'widgets/task_dialog.dart';
import 'widgets/team_permission.dart';
import 'l10n/first_day_of_week_localizations.dart';
import 'l10n/gen_l10n/app_localizations.dart';
import 'theme.dart';
import 'package:time_squirrel_client/task_reminders/in_app_task_reminders.dart';

void main() {
  FlutterError.demangleStackTrace = (StackTrace stack) {
    if (stack is Trace) return stack.vmTrace;
    if (stack is Chain) return stack.toTrace().vmTrace;
    return stack;
  };

  // A share link only shows the tasks it gives access to (see Share.link)
  final shareToken = kIsWeb ? shareTokenFromUri(Uri.base) : null;
  if (shareToken != null) {
    runSharedLinkApp(shareToken);
    return;
  }

  if (usesDesktopWindows) {
    enableDesktopWindows();
    WidgetsFlutterBinding.ensureInitialized();
    runWidget(const ProviderScope(child: DesktopWindows(child: MyApp())));
  } else {
    runApp(const ProviderScope(child: MyApp()));
  }
}

/// Entry point of the engine of `AddTaskActivity.kt` (the plus button of the tasks widget on Android): only the dialog
/// to add a task
@pragma('vm:entry-point')
void addTaskMain() => runAddTaskApp();

/// Entry point of the engine that syncs while the app is not running (`BackgroundSyncWorker.kt` on Android and
/// `BackgroundSync.swift` on iOS)
@pragma('vm:entry-point')
void backgroundSyncMain() => runBackgroundSyncApp();

final projectDetailRoute = GoRoute(
  path: ':id',
  builder: (_, state) => ProjectDetailScreen(projectId: int.parse(state.pathParameters['id']!)),
);

/// Opens [ShopScreen] with the plan that is given in the `plan` query parameter selected (see [ShopScreen.location])
final shopRoute = GoRoute(
  path: ShopScreen.path,
  builder: (_, state) => ShopScreen(
    initialPlan: PurchaseOption.values.asNameMap()[state.uri.queryParameters['plan']],
  ),
);

final routerProvider = Provider((ref) {
  return GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => const HomeScreen(),
        routes: [
          GoRoute(
            path: 'projects',
            builder: (_, __) => const ProjectsScreen(),
            routes: [projectDetailRoute],
          ),
          GoRoute(
            path: 'tasks',
            builder: (_, __) => const TasksScreen(),
          ),
          GoRoute(
            path: 'statistics',
            builder: (_, __) => const StatisticsScreen(),
          ),
          GoRoute(
            path: 'timesheets',
            builder: (_, __) => const TimesheetsScreen(),
          ),
          GoRoute(
            path: 'settings',
            builder: (_, __) => const SettingsScreen(),
          ),
        ],
      ),
      GoRoute(
        path: '/projects',
        builder: (_, __) => const ProjectsScreen(),
        routes: [projectDetailRoute],
      ),
      GoRoute(
        path: TeamScreen.path,
        builder: (_, __) => const TeamScreen(),
        routes: [
          GoRoute(
            path: HomeScreen.memberPath,
            builder: (_, state) => HomeScreen(
              member: TeamMember(
                userId: int.parse(state.pathParameters['userId']!),
                userLabel: state.uri.queryParameters['label'] ?? '',
              ),
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/statistics',
        builder: (_, __) => const StatisticsScreen(),
      ),
      GoRoute(
        path: '/timesheets',
        builder: (_, __) => const TimesheetsScreen(),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, __) => const SettingsScreen(),
      ),
      GoRoute(
        path: ServerSyncScreen.path,
        builder: (_, __) => const ServerSyncScreen(),
      ),
      shopRoute,
    ],
  );
});

var _isAddTaskDialogOpen = false;

/// Shows the dialog to add a task to [projectHashId], if the project still exists
Future<void> _showAddTaskDialog(BuildContext context, WidgetRef ref, String projectHashId) async {
  // Another tap on the button of the widget keeps the dialog that is open, with what was entered
  if (_isAddTaskDialogOpen) return;
  _isAddTaskDialogOpen = true;
  try {
    final project = await ref.read(AppDatabase.provider).projectDao.getProjectBySyncIdHash(projectHashId);
    if (project != null &&
        context.mounted &&
        await ensureCanCreate(context, ref, projectHashId: projectHashId, table: tasksTable) &&
        context.mounted) {
      await TaskDialog.show(context, projectHashId: projectHashId);
    }
  } finally {
    _isAddTaskDialogOpen = false;
  }
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Work that is not needed for the first screen starts afterwards, so the app becomes visible sooner
    if (ref.watch(firstFrameRenderedProvider).hasValue) {
      ref.watch(splitOpenRecordingsOnStartProvider);
      ref.watch(startSyncServiceProvider);
      ref.watch(proBoughtStatusProvider);
      watchFloatingNotification(ref);
      ref.watch(homeWidgetSyncProvider);
      ref.watch(backgroundSyncScheduleProvider);
      // DesktopWindows keeps reminders active while the main window is hidden.
      if (kIsWeb) ref.watch(inAppTaskRemindersProvider);
    }
    final router = ref.watch(routerProvider);
    if (ref.watch(firstFrameRenderedProvider).hasValue) {
      // Tasks that team members assigned to the user since the last sync
      ref.listen(assignedTasksProvider, (_, assigned) {
        final tasks = assigned.value;
        final context = router.routerDelegate.navigatorKey.currentContext;
        if (tasks != null && tasks.isNotEmpty && context != null) {
          AssignedTasksDialog.show(context, tasks);
        }
      });
      // Taps on the home screen widgets that open the app
      ref.listen(homeWidgetRequestProvider, (_, request) {
        switch (request.value) {
          case AddTaskRequest(:final projectHashId):
            final context = router.routerDelegate.navigatorKey.currentContext;
            if (context != null) {
              _showAddTaskDialog(context, ref, projectHashId);
            }
          case ShowTimeRequest(:final time):
            ref.read(calendarTimeRequestProvider.notifier).show(time);
            router.go('/');
          case null:
        }
      });
      // Only when the value becomes true: providers can emit it again while they reload
      ref.listen(welcomeDialogProvider, (previous, showDialog) {
        final context = router.routerDelegate.navigatorKey.currentContext;
        if ((showDialog.value ?? false) && !(previous?.value ?? false) && context != null) {
          WelcomeDialog.show(context, ref);
        }
      });
      ref.listen(trialEndedDialogProvider, (previous, showDialog) {
        final context = router.routerDelegate.navigatorKey.currentContext;
        if ((showDialog.value ?? false) && !(previous?.value ?? false) && context != null) {
          TrialEndedDialog.show(context, ref);
        }
      });
    }
    final firstDayOfWeek = ref.watch(firstDayOfWeekProvider).value;

    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        // The delegates above provide the localizations of flutter/material, but the widgets of material_ui look up
        // their own type. Without this, material_ui falls back to US English (e.g. weeks starting on Sunday in date pickers).
        // Also applies the first day of the week chosen in the settings
        FirstDayOfWeekMaterialLocalizationsDelegate(firstDayOfWeek),
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale != null) {
          for (final supportedLocale in supportedLocales) {
            if (supportedLocale.languageCode == locale.languageCode) {
              // Keeps the country, so locale specific formats like the first day of the week fit the region
              // (e.g. en_GB starts weeks on Monday, en_US on Sunday). The texts only depend on the language
              return Locale(locale.languageCode, locale.countryCode);
            }
          }
        }
        return const Locale('en');
      },
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(Brightness.dark),
      routerConfig: router,
      builder: (context, child) => Stack(
        children: [
          if (child != null) child,
          const Positioned(
            left: 0,
            bottom: 0,
            child: SafeArea(
              minimum: EdgeInsets.all(8),
              child: SyncIndicator(),
            ),
          ),
        ],
      ),
    );
  }
}
