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
import '../widgets/task_list.dart';
import 'shared_project_service.dart';

/// The [SharedProjectService] of the opened share link. Only available in [runSharedProjectApp]
final sharedProjectServiceProvider = Provider<SharedProjectService>((ref) => throw UnimplementedError());

/// Shows the tasks of the share link [token] (see [ProjectShare.link]) instead of the app. Runs without the rest of the
/// app (no router, sync or settings) and keeps everything in an in-memory database, so a link never touches the data of
/// the app (in case it is used in the same browser).
void runSharedProjectApp(String token) {
  runApp(ProviderScope(
    overrides: [
      AppDatabase.provider.overrideWith((ref) {
        final db = AppDatabase.inMemory();
        ref.onDispose(db.close);
        return db;
      }),
      sharedProjectServiceProvider.overrideWith((ref) {
        final service = SharedProjectService(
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
    child: const SharedProjectApp(),
  ));
}

class SharedProjectApp extends StatelessWidget {
  const SharedProjectApp({super.key});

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
      home: const SharedProjectScreen(),
    );
  }
}

/// The tasks of the opened share link. They are loaded when the screen is opened (or reloaded), changes are uploaded
/// right away (see [SharedProjectService]). What the link does not allow is hidden (see [sharePermissionsProvider]).
class SharedProjectScreen extends ConsumerStatefulWidget {
  const SharedProjectScreen({super.key});

  @override
  ConsumerState<SharedProjectScreen> createState() => _SharedProjectScreenState();
}

class _SharedProjectScreenState extends ConsumerState<SharedProjectScreen> {
  static const _maxWidth = 800.0;

  SharedProject? _project;
  Object? _loadError;
  bool _isLoading = true;
  StreamSubscription<Object>? _uploadErrors;

  @override
  void initState() {
    super.initState();
    final service = ref.read(sharedProjectServiceProvider);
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
      final project = await ref.read(sharedProjectServiceProvider).load();
      ref.read(sharePermissionsProvider.notifier).set(project.permissions);
      if (mounted) setState(() => _project = project);
    } catch (e, stackTrace) {
      debugPrint('The shared project could not be loaded: $e\n$stackTrace');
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
            : SnackBarAction(label: l10n.retry, onPressed: () => ref.read(sharedProjectServiceProvider).upload()),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final project = _project;
    final loadError = _loadError;

    if (project == null) {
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

    final permissions = project.permissions;
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            CircleAvatar(backgroundColor: project.project.color, radius: 10),
            const SizedBox(width: 12),
            Expanded(child: Text(project.project.name, overflow: TextOverflow.ellipsis)),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TaskProgressBar(projectHashId: project.project.syncIdHash, color: project.project.color),
                      const SizedBox(height: 12),
                      TaskList(
                        projectHashId: project.project.syncIdHash,
                        fontSize: 14,
                        showAddButton: permissions.canCreate,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
