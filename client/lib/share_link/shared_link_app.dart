import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/first_day_of_week_localizations.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/share_permissions_provider.dart';
import '../services/server_client.dart';
import '../services/web_service.dart';
import '../theme.dart';
import '../widgets/statistics/task_progress_bar.dart';
import '../providers/tasks_provider.dart';
import '../widgets/task_dialog.dart';
import '../widgets/task_list.dart';
import 'share.dart';
import 'shared_link_service.dart';

/// The [SharedLinkService] of the opened share link. Only available in [runSharedLinkApp]
final sharedLinkServiceProvider = Provider<SharedLinkService>((ref) => throw UnimplementedError());

/// Shows the tasks of the share link [token] (see [Share.link]) instead of the app. Runs without the rest of the
/// app (no router, sync or settings) and keeps everything in an in-memory database, so a link never touches the data of
/// the app (in case it is used in the same browser).
void runSharedLinkApp(String token) {
  runApp(ProviderScope(
    overrides: [
      AppDatabase.provider.overrideWith((ref) {
        final db = AppDatabase.inMemory();
        ref.onDispose(db.close);
        return db;
      }),
      sharedLinkServiceProvider.overrideWith((ref) {
        final service = SharedLinkService(
          db: ref.watch(AppDatabase.provider),
          server: ServerClient(),
          // The web app is served by the server that created the link
          baseUrl: Uri.base.origin,
          token: token,
        );
        ref.onDispose(service.dispose);
        return service;
      }),
    ],
    child: const SharedLinkApp(),
  ));
}

class SharedLinkApp extends StatelessWidget {
  const SharedLinkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      // Like MyApp in main.dart
      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        const FirstDayOfWeekMaterialLocalizationsDelegate(null),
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
      home: const SharedLinkScreen(),
    );
  }
}

/// The tasks of the opened share link: all tasks of a project, or a single task (see [ShareType]). They are loaded when
/// the screen is opened (or reloaded), changes are uploaded right away (see [SharedLinkService]). What the link does not allow is hidden (see [sharePermissionsProvider]).
class SharedLinkScreen extends ConsumerStatefulWidget {
  const SharedLinkScreen({super.key});

  @override
  ConsumerState<SharedLinkScreen> createState() => _SharedLinkScreenState();
}

class _SharedLinkScreenState extends ConsumerState<SharedLinkScreen> {
  static const _maxWidth = 800.0;

  SharedLink? _link;

  /// Counts the loads, so the fields of a shared task show what was loaded instead of what was entered before
  int _loads = 0;
  Object? _loadError;
  bool _isLoading = true;
  StreamSubscription<Object>? _uploadErrors;

  @override
  void initState() {
    super.initState();
    final service = ref.read(sharedLinkServiceProvider);
    _uploadErrors = service.uploadErrors.listen(_showUploadError);
    _load();
  }

  @override
  void dispose() {
    _uploadErrors?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final link = await ref.read(sharedLinkServiceProvider).load();
      ref.read(sharePermissionsProvider.notifier).set(link.permissions);
      if (mounted) {
        setState(() {
          _link = link;
          ++_loads;
        });
      }
    } catch (e, stackTrace) {
      debugPrint('The share link could not be loaded: $e\n$stackTrace');
      if (mounted) setState(() => _loadError = e);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showUploadError(Object error) {
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    final isRefused = error is ServerException && error.errorKey == 'errorNoEntryPermission';
    if (isRefused) {
      // Nothing was saved and the permissions of the link were probably changed
      _load();
    }
    final message = error is! ServerException
        ? l10n.shareChangesNotSaved
        : (isRefused ? l10n.shareChangeRefused : error.message);
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(message),
        action: error is ServerException
            ? null
            : SnackBarAction(label: l10n.retry, onPressed: () => ref.read(sharedLinkServiceProvider).upload()),
      ));
  }

  /// The details of the task of a link of a task, which can be changed right there
  Widget _buildTask(SharedLink link) {
    final tasks = ref.watch(tasksForProjectProvider(link.projectHashId));
    // The in-memory database contains nothing but the task of the link
    // Only missing while the database is read: the link can not delete it, and loading fails without it
    final task = tasks.asData?.value.firstOrNull;
    if (task == null) return const Center(child: CircularProgressIndicator());
    return TaskDialog(
      key: ValueKey(_loads),
      projectHashId: task.projectHashId,
      initialTask: task,
      embedded: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final link = _link;
    final loadError = _loadError;

    if (link == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.appTitle)),
        body: Center(
          child: _isLoading || loadError == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        loadError is ServerException ? loadError.message : l10n.shareCouldNotLoad,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _load, child: Text(l10n.retry)),
                    ],
                  ),
                ),
        ),
      );
    }

    final permissions = link.permissions;
    final project = link.project;
    return Scaffold(
      appBar: AppBar(
        // A link of a task does not reveal its project
        title: project == null
            ? Text(l10n.sharedTask)
            : Row(
                children: [
                  CircleAvatar(backgroundColor: project.color, radius: 10),
                  const SizedBox(width: 12),
                  Expanded(child: Text(project.name, overflow: TextOverflow.ellipsis)),
                ],
              ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l10n.reload,
            onPressed: _isLoading ? null : _load,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _maxWidth),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: switch (link.shareType) {
                    ShareType.project => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (project != null) ...[
                            TaskProgressBar(projectHashId: project.syncIdHash, color: project.color),
                            const SizedBox(height: 12),
                          ],
                          // The in-memory database contains nothing but the tasks of the link
                          TaskList(
                            projectHashId: link.projectHashId,
                            fontSize: 14,
                            showAddButton: permissions.canCreate,
                          ),
                        ],
                      ),
                    ShareType.task => _buildTask(link),
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
