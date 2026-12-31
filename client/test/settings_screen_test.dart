import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/screens/settings_screen.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  testScreen('SettingsScreen shows "Sync not enabled" and hides account features without sync state', (tester) async {
    await pumpScreen(tester, const SettingsScreen(), db: db, syncService: createTestSyncService(db));

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Sync'), findsOneWidget);
    expect(find.text('Sync not enabled'), findsOneWidget);
    expect(find.text('Set up sync'), findsOneWidget);
    expect(find.widgetWithText(SwitchListTile, 'Enable server sync'), findsNothing);
    expect(find.byTooltip('Sync Now'), findsNothing);
    expect(find.text('Add device'), findsNothing);
    expect(find.text('CalDAV Access'), findsNothing);
  });

  testScreen('SettingsScreen enables switch and shows server status when userId and token are present', (tester) async {
    await db.syncStates.saveConnection(
      url: 'http://myserver.com',
      userId: 42,
      token: 'valid-token',
    );
    await db.syncStates.setEnabled(false);
    final syncService = createTestSyncService(db);

    await pumpScreen(tester, const SettingsScreen(), db: db, syncService: syncService);

    expect(find.text('Sync not enabled'), findsOneWidget);
    final switchFinder = find.widgetWithText(SwitchListTile, 'Enable server sync');
    expect(tester.widget<SwitchListTile>(switchFinder).onChanged, isNotNull);
    expect(tester.widget<SwitchListTile>(switchFinder).value, false);

    // Syncing is only possible while sync is enabled
    final syncButton = find.widgetWithIcon(IconButton, Icons.sync);
    expect(find.byTooltip('Sync Now'), findsOneWidget);
    expect(find.text('Sync Now'), findsNothing);
    expect(tester.widget<IconButton>(syncButton).onPressed, isNull);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(tester.widget<IconButton>(syncButton).onPressed, isNotNull);
    expect(find.text('Server sync (http://myserver.com)'), findsOneWidget);
    final state = await syncService.getSyncState();
    expect(state?.url, 'http://myserver.com');
    expect(state?.cloudSync, false);
    expect(state?.enabled, true);
    expect(state?.userId, 42);
    expect(state?.token, 'valid-token');
  });

  testScreen('SettingsScreen saves the setting to show the floating notification while recording', (tester) async {
    await pumpScreen(tester, const SettingsScreen(), db: db, syncService: createTestSyncService(db), premium: true);

    final switchFinder = find.widgetWithText(SwitchListTile, 'Show floating notification while recording');
    await tester.scrollUntilVisible(switchFinder, 100, scrollable: find.byType(Scrollable).first);
    // On by default
    expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
    expect(await db.settingsDao.loadBool(SettingsKey.showRecordingFloatingNotification), isFalse);
  });

  testScreen('App can navigate to Settings and set up sync with a new account on a self hosted server', (tester) async {
    final server = FakeServer((request) => switch (request.path) {
          '/api/user/createUser' => {'userId': 1, 'token': 'test-token'},
          _ => null,
        });
    final syncService = createTestSyncService(db, server);
    addTearDown(syncService.dispose);

    await pumpApp(tester, db: db, syncService: syncService);
    expect(find.text('Home'), findsOneWidget);

    tester.firstState<ScaffoldState>(find.byType(Scaffold)).openDrawer();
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
    await tester.enterText(find.widgetWithText(TextField, 'Domain name'), 'testserver.com/');
    await tester.pump();
    await tester.tap(find.text('Create new'));
    await tester.pumpAndSettle();

    // Creating an account has to be confirmed
    expect(find.textContaining('Do you want to create a new sync account?'), findsOneWidget);
    expect(server.requests, isEmpty);
    await tester.tap(find.widgetWithText(TextButton, 'Create new'));
    await tester.pumpAndSettle();

    expect(server.requests.first.url.toString(), 'https://testserver.com/api/user/createUser');
    // A success dialog is shown instead of the sync options, closing it returns to the settings
    expect(find.text('Sync is set up'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await tester.pumpAndSettle();
    expect(find.text('Sync not enabled'), findsNothing);
    expect(find.text('Enable server sync'), findsOneWidget);
    final syncState = await syncService.getSyncState();
    expect(syncState?.url, 'https://testserver.com');
    expect(syncState?.userId, 1);
    expect(syncState?.token, 'test-token');
    expect(syncState?.enabled, true);
  });
}
