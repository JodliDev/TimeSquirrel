import 'dart:convert';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/providers/auth_provider.dart';
import 'package:time_squirrel_client/screens/settings_screen.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    db = AppDatabase.forTesting(inMemory);
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('SettingsScreen shows "Sync not enabled" and hides account features without sync state',
      (tester) async {
    final syncService = SyncService(db: db, web: WebService(client: _okClient()), autoInit: false, getDeviceName: testDeviceName);
    await pumpScreen(tester, db, syncService, const SettingsScreen());

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Sync'), findsOneWidget);
    expect(find.text('Sync not enabled'), findsOneWidget);
    expect(find.text('Set up sync'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Sync Now'), findsNothing);
    expect(find.text('Add device'), findsNothing);
    expect(find.text('CalDAV Access'), findsNothing);
  });

  testWidgets('SettingsScreen enables switch and shows server status when userId and token are present',
      (tester) async {
    await db.syncStates.saveConnection(
      url: 'http://myserver.com',
      userId: 42,
      userName: 'test-name',
      token: 'valid-token',
    );
    await db.syncStates.setEnabled(false);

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
    final syncService = SyncService(db: db, web: webService, autoInit: false, getDeviceName: testDeviceName);

    await pumpScreen(tester, db, syncService, const SettingsScreen());

    expect(find.text('Sync not enabled'), findsOneWidget);

    // Switch should be enabled
    final switchFinder = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNotNull);
    expect(tester.widget<SwitchListTile>(switchFinder).value, false);

    // Toggle switch
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(find.text('Server sync (http://myserver.com)'), findsOneWidget);
    final state = await syncService.getSyncState();
    expect(state?.url, 'http://myserver.com');
    expect(state?.cloudSync, false);
    expect(state?.enabled, true);
    expect(state?.userId, 42);
    expect(state?.token, 'valid-token');

    // Drift streams leave a timer behind when they are cancelled
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('App can navigate to Settings and set up sync with a new account on a self hosted server',
      (tester) async {
    final requests = <String>[];
    final mockClient = MockClient((request) async {
      requests.add(request.url.toString());
      if (request.url.path == '/api/createUser') {
        return http.Response(jsonEncode({'success': true, 'data': {'userId': 1, 'userName': 'test-name', 'token': 'test-token'}}), 200);
      }
      return http.Response(jsonEncode({'success': true}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);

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

    // Home screen is shown
    expect(find.text('Home'), findsOneWidget);

    final ScaffoldState state = tester.firstState(find.byType(Scaffold));
    state.openDrawer();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Sync not enabled'), findsOneWidget);

    await tester.tap(find.text('Set up sync'));
    await tester.pumpAndSettle();

    // Cloud sync is selected by default, a self hosted server requires a domain
    expect(find.text('Domain name'), findsNothing);
    await tester.tap(find.text('Self hosted'));
    await tester.pumpAndSettle();
    expect(find.text('Domain name'), findsOneWidget);
    expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Create new')).enabled, false);
    await tester.enterText(find.byType(TextField), 'testserver.com/');
    await tester.pump();
    await tester.tap(find.text('Create new'));
    await tester.pumpAndSettle();

    expect(requests.first, 'https://testserver.com/api/createUser');
    expect(find.text('Server sync (https://testserver.com)'), findsOneWidget);
    final syncState = await syncService.getSyncState();
    expect(syncState?.url, 'https://testserver.com');
    expect(syncState?.userId, 1);
    expect(syncState?.userName, 'test-name');
    expect(syncState?.token, 'test-token');
    expect(syncState?.enabled, true);

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}

http.Client _okClient() => MockClient((request) async => http.Response(jsonEncode({'success': true}), 200));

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
