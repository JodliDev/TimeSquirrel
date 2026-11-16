import 'dart:convert';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/providers/auth_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/screens/settings_screen.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    db = AppDatabase.forTesting(inMemory);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('SettingsScreen disables enable switch and hides checkmark when not logged in',
      (tester) async {
    final mockClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Sync OK',
          'data': null,
        }),
        200,
      );
    });

    final webService = WebService(client: mockClient);
    final syncService = SyncService(db: db, web: webService, autoInit: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Server Sync'), findsOneWidget);
    expect(find.text('Server URL'), findsOneWidget);
    expect(find.text('Enable server sync'), findsOneWidget);
    expect(find.text('Sync Now'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
    expect(find.text('Register'), findsNothing);
    expect(find.byIcon(Icons.check), findsNothing);
    expect(find.text('CalDAV Access'), findsNothing);

    // Login button should be disabled when server URL is empty
    final loginButtonFinder = find.widgetWithText(ElevatedButton, 'Login');
    expect(tester.widget<ElevatedButton>(loginButtonFinder).onPressed, isNull);

    // Switch should be disabled because userId and token are null
    final switchFinder = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNull);

    // Enter server URL
    await tester.enterText(find.byType(TextFormField).first, 'http://myserver.com');
    await tester.pumpAndSettle();

    // Login button should now be enabled
    expect(tester.widget<ElevatedButton>(loginButtonFinder).onPressed, isNotNull);

    // Switch should still be disabled because userId and token are null
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNull);
    expect(find.byIcon(Icons.check), findsNothing);
  });

  testWidgets('SettingsScreen enables switch and shows checkmark when userId and token are present',
      (tester) async {
    await db.syncStateDao.savePrimarySyncState(
      url: 'http://myserver.com',
      enabled: false,
      userId: 42,
      token: 'valid-token',
    );

    final mockClient = MockClient((request) async {
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Sync OK',
          'data': null,
        }),
        200,
      );
    });

    final webService = WebService(client: mockClient);
    final syncService = SyncService(db: db, web: webService, autoInit: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Checkmark should be visible
    expect(find.byIcon(Icons.check), findsOneWidget);

    // Switch should be enabled
    final switchFinder = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNotNull);
    expect(tester.widget<SwitchListTile>(switchFinder).value, false);

    // Toggle switch
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    final state = await syncService.getPrimarySyncState();
    expect(state?.url, 'http://myserver.com');
    expect(state?.enabled, true);
    expect(state?.userId, 42);
    expect(state?.token, 'valid-token');

    // Drift streams leave a timer behind when they are cancelled
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('SettingsScreen manages CalDAV access entries when logged in', (tester) async {
    await db.syncStateDao.savePrimarySyncState(
      url: 'https://myserver.com/',
      enabled: true,
      userId: 42,
      token: 'valid-token',
    );
    await db.projectDao.addProject(name: 'Work', color: Colors.blue);
    final project = (await db.projectDao.getAllProjects()).single;

    final requests = <String, Map<String, dynamic>>{};
    final expires = DateTime(2027, 5, 1).millisecondsSinceEpoch;
    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      requests[request.url.path] = body;
      final data = switch (request.url.path) {
        '/api/caldavSessions/list' => [
            {'sessionId': 1, 'description': 'Phone', 'token': 'phone-password', 'expires': expires},
          ],
        '/api/caldavSessions/create' => {
            'sessionId': 2,
            'description': body['description'],
            'token': 'laptop-password',
            'expires': expires,
          },
        _ => null,
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('CalDAV Access'), findsOneWidget);
    expect(requests['/api/caldavSessions/list'], {'userId': 42, 'token': 'valid-token'});
    expect(find.text('https://myserver.com/caldav/'), findsOneWidget);
    expect(find.text('https://myserver.com/caldav/calendars/42/'), findsOneWidget);
    expect(find.text('https://myserver.com/caldav/calendars/42/${project.syncIdHash}/'), findsOneWidget);

    // Credentials are only shown when expanded
    expect(find.text('Phone'), findsOneWidget);
    expect(find.text('phone-password'), findsNothing);
    await tester.ensureVisible(find.text('Phone'));
    await tester.tap(find.text('Phone'));
    await tester.pumpAndSettle();
    expect(find.text('phone-password'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);

    // Add an entry (expanded automatically)
    await tester.ensureVisible(find.text('Add access'));
    await tester.tap(find.text('Add access'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Laptop');
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();
    expect(requests['/api/caldavSessions/create'], {'userId': 42, 'token': 'valid-token', 'description': 'Laptop'});
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('laptop-password'), findsOneWidget);

    // Delete the first entry
    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(requests['/api/caldavSessions/delete'], {'userId': 42, 'token': 'valid-token', 'sessionId': 1});
    expect(find.text('Phone'), findsNothing);
    expect(find.text('Laptop'), findsOneWidget);

    // Drift streams leave a timer behind when they are cancelled
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('App opens without redirect to login and can navigate to Settings',
      (tester) async {
    final mockClient = MockClient((request) async {
      if (request.url.path == '/login') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'userId': 1,
              'token': 'test-token',
            }
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Sync OK',
        }),
        200,
      );
    });

    final webService = WebService(client: mockClient);
    final syncService = SyncService(db: db, web: webService, autoInit: false);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Home screen is shown (not redirected to login)
    expect(find.text('Home'), findsOneWidget);

    // Open drawer
    final ScaffoldState state = tester.firstState(find.byType(Scaffold));
    state.openDrawer();
    await tester.pumpAndSettle();

    // Tap Settings
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    // Settings screen is open
    expect(find.text('Server Sync'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsNothing);

    // Enter server URL so Login button becomes enabled
    await tester.enterText(find.byType(TextFormField).first, 'http://testserver.com');
    await tester.pumpAndSettle();

    // Tap Login from Settings
    await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
    await tester.pumpAndSettle();

    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text("Don't have an account? Register"), findsNothing);

    // Fill in credentials and log in
    await tester.enterText(find.byType(TextFormField).at(0), 'myuser');
    await tester.enterText(find.byType(TextFormField).at(1), 'mypassword');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
    await tester.pumpAndSettle();

    // Should pop back to Settings screen
    expect(find.text('Server Sync'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);

    final syncState = await syncService.getPrimarySyncState();
    expect(syncState?.userId, 1);
    expect(syncState?.token, 'test-token');
    expect(syncState?.enabled, true);

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

class FakeAuthNotifier extends AuthNotifier {
  final AuthState initial;
  FakeAuthNotifier(this.initial);

  @override
  AuthState build() => initial;

  @override
  Future<void> login(String username, String password) async {
    state = AuthState(userId: 1, token: 'fake-token');
  }

  @override
  Future<void> register(String username, String password) async {
    state = AuthState(userId: 1, token: 'fake-token');
  }

  @override
  Future<void> logout() async {
    state = AuthState();
  }
}
