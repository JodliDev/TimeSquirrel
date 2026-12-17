import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../floating_notification/mobile/mobile_notifications.dart';
import '../l10n/first_day_of_week_localizations.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/first_day_of_week_provider.dart';
import '../theme.dart';
import '../widgets/task_dialog.dart';
import '../widgets/team_permission.dart';
import 'home_widget_service.dart';

/// Talks to `AddTaskActivity.kt`: it sends `show` with the project, this app answers with `ready` once and `close`
/// after each dialog. Keep the names in sync.
const _channel = MethodChannel('at.jodlidev.timesquirrel/add_task');

/// Shows only [TaskDialog] to add a task, above whatever is behind it (the background is transparent).
/// Used by the plus button of the tasks widget on Android, see `addTaskMain` in main.dart. Runs without the rest of the
/// app (no router, home screen or sync).
///
/// The engine of this app is kept alive between the dialogs (see `AddTaskActivity.kt`): the database isolate that
/// is shared with the app may belong to it, and would stay registered but unreachable if the engine was destroyed.
void runAddTaskApp() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: _AddTaskApp()));
}

class _AddTaskApp extends ConsumerStatefulWidget {
  const _AddTaskApp();

  @override
  ConsumerState<_AddTaskApp> createState() => _AddTaskAppState();
}

class _AddTaskAppState extends ConsumerState<_AddTaskApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  var _isShowing = false;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'show' && call.arguments is String) {
        _show(call.arguments as String);
      }
    });
    _channel.invokeMethod<void>('ready');
  }

  Future<void> _show(String projectHashId) async {
    // A second tap on the button brings back the dialog that is open
    if (_isShowing) return;
    _isShowing = true;
    try {
      final context = _navigatorKey.currentContext;
      if (context != null &&
          await ensureCanCreate(context, ref, projectHashId: projectHashId, table: tasksTable) &&
          context.mounted) {
        await TaskDialog.show(context, projectHashId: projectHashId);
      }
      // Like the buttons of the widgets: the app may not be running to update the widgets and the reminders
      final db = ref.read(AppDatabase.provider);
      await updateHomeWidgets(db);
      await refreshFloatingNotification(db);
    } finally {
      _isShowing = false;
      await _channel.invokeMethod<void>('close');
    }
  }

  @override
  Widget build(BuildContext context) {
    final firstDayOfWeek = ref.watch(firstDayOfWeekProvider).value;
    return MaterialApp(
      navigatorKey: _navigatorKey,
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      // Like MyApp in main.dart
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        FirstDayOfWeekMaterialLocalizationsDelegate(firstDayOfWeek),
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale != null) {
          for (final supportedLocale in supportedLocales) {
            if (supportedLocale.languageCode == locale.languageCode) {
              return Locale(locale.languageCode, locale.countryCode);
            }
          }
        }
        return const Locale('en');
      },
      theme: buildAppTheme(),
      darkTheme: buildAppTheme(Brightness.dark),
      color: const Color(0x00000000),
      home: const SizedBox.expand(),
    );
  }
}
