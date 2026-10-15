import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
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

  testWidgets('SettingsScreen renders and allows configuring URL and enabling sync',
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
    expect(find.text('Register'), findsOneWidget);

    // Enter server URL
    await tester.enterText(find.byType(TextFormField).first, 'http://myserver.com');
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    // Verify sync state in db
    final state = await syncService.getPrimarySyncState();
    expect(state?.url, 'http://myserver.com');
    expect(state?.enabled, true);

    // Tap Sync Now
    await tester.tap(find.text('Sync Now'));
    await tester.pumpAndSettle();

    expect(find.text('Sync OK'), findsOneWidget);
    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('App opens without redirect to login and can navigate to Settings',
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
          authProvider.overrideWith(() => FakeAuthNotifier(AuthState())),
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

    // Tap Login from Settings
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Username'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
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
