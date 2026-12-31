import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/server_services_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/server_sync_screen.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/widgets/join_code_dialog.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  /// A [SyncService] that sends its requests to [server] and is disposed after the test
  SyncService createSyncService(FakeServer server) {
    final syncService = createTestSyncService(db, server);
    addTearDown(syncService.dispose);
    return syncService;
  }

  /// Shows the app with [router], and pushes [push] afterwards if it is set
  Future<void> pumpRouter(WidgetTester tester, SyncService syncService, GoRouter router, {String? push, FakeShop? shop}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
          serverClientProvider.overrideWith((ref) => syncService.server),
          deviceNameProvider.overrideWithValue(testDeviceName),
          if (shop != null) purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao)),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    if (push != null) router.push(push);
    await tester.pumpAndSettle();
  }

  /// A router with a previous screen, so the [ServerSyncScreen] can be pushed on top of it (and closed)
  GoRouter routerWithPreviousScreen() => GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Previous'))),
        GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
      ]);

  /// Expects the dialog after setting up sync, and that closing it returns to the previous screen
  Future<void> expectSuccessDialog(WidgetTester tester, {bool cloudSync = false}) async {
    expect(find.text('Sync is set up'), findsOneWidget);
    expect(find.textContaining('Settings > Set up sync > Add device'), findsOneWidget);
    expect(find.textContaining('add an email address'), findsOneWidget);
    expect(find.textContaining('CalDAV'), findsOneWidget);
    expect(find.textContaining('set up teams'), findsOneWidget);
    expect(find.textContaining('only free for the first two weeks'), cloudSync ? findsOneWidget : findsNothing);
    expect(find.text('Disconnect current sync'), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await tester.pumpAndSettle();
    expect(find.byType(ServerSyncScreen), findsNothing);
    expect(find.text('Previous'), findsOneWidget);
  }

  /// Opens the screen to join an existing account on the self hosted server http://myserver.com
  Future<void> openJoinSelfHosted(WidgetTester tester) async {
    await tester.tap(find.text('Self hosted'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Domain name'), 'http://myserver.com');
    await tester.pump();
    await tester.tap(find.text('Join existing'));
    await tester.pumpAndSettle();
  }

  testScreen('ServerSyncScreen manages CalDAV access entries when logged in', (tester) async {
    await db.syncStates.saveConnection(url: 'https://myserver.com/', userId: 42, token: 'valid-token');
    final projectHashId = await addTestProject(db, name: 'Work', color: Colors.blue);
    final expires = DateTime(2027, 5, 1).millisecondsSinceEpoch;
    final server = FakeServer((request) => switch (request.path) {
          '/api/caldavSession/list' => [
              {'sessionId': 1, 'description': 'Phone', 'token': 'phone-password', 'expires': expires},
            ],
          '/api/caldavSession/create' => {
              'sessionId': 2,
              'description': request.body['description'],
              'token': 'laptop-password',
              'expires': expires,
            },
          _ => null,
        });

    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: createSyncService(server), premium: true);

    expect(find.text('CalDAV Access'), findsOneWidget);
    expect(server.lastBodyOf('/api/caldavSession/list'), {'userId': 42, 'token': 'valid-token'});
    expect(find.text('https://myserver.com/caldav/'), findsOneWidget);
    // The other URLs are only shown when expanded
    expect(find.text('https://myserver.com/caldav/calendars/42/'), findsNothing);
    expect(find.text('https://myserver.com/caldav/calendars/42/$projectHashId/'), findsNothing);
    await tester.ensureVisible(find.text('More URLs'));
    await tester.tap(find.text('More URLs'));
    await tester.pumpAndSettle();
    expect(find.text('https://myserver.com/caldav/calendars/42/'), findsOneWidget);
    expect(find.text('https://myserver.com/caldav/calendars/42/$projectHashId/'), findsOneWidget);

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
    expect(server.lastBodyOf('/api/caldavSession/create'), {'userId': 42, 'token': 'valid-token', 'description': 'Laptop'});
    expect(find.text('Laptop'), findsOneWidget);
    expect(find.text('laptop-password'), findsOneWidget);

    // Delete the first entry
    await tester.tap(find.byTooltip('Delete').first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(server.lastBodyOf('/api/caldavSession/delete'), {'userId': 42, 'token': 'valid-token', 'sessionId': 1});
    expect(find.text('Phone'), findsNothing);
    expect(find.text('Laptop'), findsOneWidget);
  });

  testScreen('ServerSyncScreen searches the join code of another device and approves it after confirmation', (tester) async {
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 42, token: 'valid-token');
    final server = FakeServer((request) => switch (request.path) {
          '/api/caldavSession/list' => [],
          '/api/join/search' => {'newDescription': 'Pixel 8'},
          _ => null,
        });
    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: createSyncService(server));

    expect(find.text('Server sync (https://myserver.com)'), findsOneWidget);
    final addButton = find.widgetWithText(FilledButton, 'Add device');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    // Explains how to get the code on the other device
    expect(find.textContaining('Settings > Set up sync > Join existing > Via another device'), findsOneWidget);

    // Only complete codes can be submitted
    await tester.enterText(find.byType(TextField).last, 'ab3');
    await tester.pump();
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Add')).onPressed, isNull);
    // Lower case is converted and other characters are removed
    await tester.enterText(find.byType(TextField).last, 'ab3-cd4e');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();

    expect(server.lastBodyOf('/api/join/search'), {'userId': 42, 'token': 'valid-token', 'joinCode': 'AB3CD4'});
    expect(find.text('Do you want to give "Pixel 8" access to your synced data?'), findsOneWidget);
    expect(server.paths, isNot(contains('/api/join/approve')));

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(server.lastBodyOf('/api/join/approve'), {
      'userId': 42,
      'token': 'valid-token',
      'joinCode': 'AB3CD4',
      'existingDescription': 'Test device',
    });
    expect(find.text('Device was added'), findsOneWidget);
  });

  testScreen('ServerSyncScreen only shows the email field and disconnect button when sync is set up', (tester) async {
    final server = FakeServer();
    final syncService = createSyncService(server);
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');
    await pumpRouter(tester, syncService, routerWithPreviousScreen(), push: '/serverSync');

    expect(find.text('Join existing'), findsNothing);
    expect(find.text('Create new'), findsNothing);
    expect(find.text('Server sync (https://myserver.com)'), findsOneWidget);
    expect(find.text('Email address (optional)'), findsOneWidget);
    expect(find.text('Only used to restore your account or to inform you about security breaches.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' me@example.com ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(server.lastBodyOf('/api/user/saveSyncEmail'), {'userId': 3, 'token': 'token', 'email': 'me@example.com'});
    expect((await syncService.getSyncState())?.email, 'me@example.com');

    // The snack bar covers the button at the bottom of the screen until it disappears
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
    await tester.ensureVisible(find.text('Disconnect current sync'));
    await tester.tap(find.text('Disconnect current sync'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No data is deleted from the server'), findsOneWidget);
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();

    // The session of this device is deleted on the server
    expect(server.lastBodyOf('/api/session/deleteCurrent'), {'userId': 3, 'token': 'token'});
    expect({for (final request in server.requests) request.url.host}, {'myserver.com'});
    expect(find.text('Sync was disconnected'), findsOneWidget);
    final syncState = await syncService.getSyncState();
    expect(syncState?.hasCredentials, false);
    expect(syncState?.email, isNull);
    expect(find.text('Join existing'), findsOneWidget);
    expect(find.text('Email address (optional)'), findsNothing);
  });

  testScreen('ServerSyncScreen disconnects even if the server can not be reached', (tester) async {
    final syncService = createSyncService(FakeServer((request) => throw http.ClientException('offline')));
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');
    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: syncService);

    await tester.ensureVisible(find.text('Disconnect current sync'));
    await tester.tap(find.text('Disconnect current sync'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();

    expect(find.textContaining('the server could not be reached'), findsOneWidget);
    expect((await syncService.getSyncState())?.hasCredentials, false);
  });

  group('ServerSyncScreen shows the cloud payment state', () {
    Future<void> saveCloudSync(CloudPaymentState payment) async {
      await db.syncStates.saveConnection(cloudSync: true, userId: 3, token: 'token');
      await db.syncStates.saveCloudPaymentState(payment);
    }

    Future<void> pumpCloud(WidgetTester tester, CloudPaymentState payment) async {
      await saveCloudSync(payment);
      await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: createSyncService(FakeServer()));
    }

    testScreen('with the remaining days of the trial', (tester) async {
      await pumpCloud(tester, CloudPaymentState(demoExpiresDate: DateTime.now().add(const Duration(days: 12, minutes: -1))));

      expect(find.text('Your cloud sync trial ends in 12 days'), findsOneWidget);
      // Shown in its own card above the card of the connection
      final paymentCard = find.ancestor(of: find.text('Your cloud sync trial ends in 12 days'), matching: find.byType(Card));
      expect(find.descendant(of: paymentCard, matching: find.byType(TextField)), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsOneWidget);
    });

    testScreen('when it expired', (tester) async {
      await pumpCloud(tester, const CloudPaymentState(paymentExpired: true));

      expect(find.textContaining('Your cloud sync has expired'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsOneWidget);
    });

    testScreen('and opens the cloud sync tab of the shop to unlock it', (tester) async {
      await saveCloudSync(const CloudPaymentState(paymentExpired: true));
      final router = GoRouter(initialLocation: '/serverSync', routes: [
        GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
        shopRoute,
      ]);
      await pumpRouter(tester, createSyncService(FakeServer()), router);

      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await tester.pumpAndSettle();

      expect(find.byType(ShopScreen), findsOneWidget);
      expect(tester.widget<ShopScreen>(find.byType(ShopScreen)).initialPlan, PurchaseOption.cloud);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Cloud sync')).selected, isTrue);
    });

    testScreen('as active when it is unlocked', (tester) async {
      await pumpCloud(tester, const CloudPaymentState());

      expect(find.textContaining('Your cloud sync'), findsNothing);
      expect(find.textContaining('Cloud sync and Pro are unlocked'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsNothing);
    });

    group('with a button to use the purchase of this device', () {
      late FakeShop shop;
      late String ownId;

      /// Grants [option] to the own app user id. Not in setUp, which runs outside of the zone of the widget test:
      /// changes of the purchase info of the same database wait for each other (see PurchaseService)
      Future<void> grant(PurchaseOption option) async {
        shop = FakeShop();
        ownId = await shop.create(db.settingsDao).getOwnAppUserId();
        shop.revenueCat.grant(ownId, option, expiry: DateTime.now().add(const Duration(days: 30)));
      }

      Future<FakeServer> pumpWithShop(WidgetTester tester) async {
        await saveCloudSync(const CloudPaymentState(paymentExpired: true));
        final server = FakeServer((request) => switch (request.path) {
              '/api/user/setPurchaseId' => {'isDemo': false, 'demoExpiresDate': 0},
              _ => null,
            });
        await pumpScreen(
          tester,
          const ServerSyncScreen(),
          db: db,
          syncService: createSyncService(server),
          overrides: [purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao))],
        );
        return server;
      }

      testScreen('which lets the account use it', (tester) async {
        await grant(PurchaseOption.cloud);
        final server = await pumpWithShop(tester);

        await tester.tap(find.widgetWithText(OutlinedButton, 'Activate purchase'));
        await tester.pumpAndSettle();
        expect(find.text('Use purchase for sync account?'), findsOneWidget);
        await tester.tap(find.text('Use'));
        await tester.pumpAndSettle();

        expect(server.lastBodyOf('/api/user/setPurchaseId'), containsPair('purchaseId', ownId));
        expect(find.text('Your sync account now uses your purchase'), findsOneWidget);
      });

      testScreen('that is hidden without a subscription for the account', (tester) async {
        // A team subscription can only be used by the team
        await grant(PurchaseOption.teamUnlimited);
        final server = await pumpWithShop(tester);
        expect(find.widgetWithText(OutlinedButton, 'Activate purchase'), findsNothing);
        expect(server.paths, isNot(contains('/api/user/getPurchaseIds')));
      });
    });
  });

  testScreen('ServerSyncScreen lists the connected devices and removes another device', (tester) async {
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 42, token: 'valid-token');
    final server = FakeServer((request) => switch (request.path) {
          '/api/caldavSession/list' => [],
          '/api/session/list' => [
              {'sessionId': 1, 'description': 'Laptop', 'lastSync': null, 'expires': 4102444800000, 'isCurrent': 1},
              {'sessionId': 2, 'description': 'Old phone', 'lastSync': 1700000000000, 'expires': 4102444800000, 'isCurrent': 0},
            ],
          _ => null,
        });
    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: createSyncService(server));

    expect(find.text('Connected devices'), findsOneWidget);
    expect(find.text('Laptop (This device)'), findsOneWidget);
    expect(find.text('Old phone'), findsOneWidget);
    // Only other devices can be removed here
    expect(find.byTooltip('Remove device'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Remove device'));
    await tester.tap(find.byTooltip('Remove device'));
    await tester.pumpAndSettle();
    expect(find.text('"Old phone" will not be able to sync anymore. Its local data is not deleted. Are you sure?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(server.lastBodyOf('/api/session/delete'), {'userId': 42, 'token': 'valid-token', 'sessionId': 2});
    expect(find.text('Old phone'), findsNothing);
  });

  testScreen('ServerSyncScreen shows an error if the email address already exists', (tester) async {
    final syncService = createSyncService(FakeServer(
      (request) => request.path == '/api/user/saveSyncEmail' ? const FakeServerError('emailAlreadyExists') : null,
    ));
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');
    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: syncService);

    await tester.enterText(find.byType(TextField), 'taken@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('This email address is already used by another account'), findsOneWidget);
    expect((await syncService.getSyncState())?.email, isNull);
  });

  testScreen('ServerSyncScreen joins via email and lets the user correct a wrong code', (tester) async {
    final server = FakeServer((request) => switch (request.path) {
          '/api/join/requestEmail' => {'joinSecret': 'secret'},
          '/api/join/approveEmail' => request.body['joinCode'] == 'K7Q3XM'
              ? {'userId': 9, 'token': 'email-token'}
              : const FakeServerError('joinCodeWrong'),
          _ => null,
        });
    final syncService = createSyncService(server);
    await pumpRouter(tester, syncService, routerWithPreviousScreen(), push: '/serverSync');

    await openJoinSelfHosted(tester);
    await tester.tap(find.text('Via email'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Send code')).onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Email address'), 'me@example.com');
    await tester.pump();
    await tester.tap(find.text('Send code'));
    await pumpDialog(tester);

    expect(server.lastBodyOf('/api/join/requestEmail'), {'email': 'me@example.com', 'newDescription': 'Test device'});
    expect(find.text('Enter the code that was just sent to me@example.com.'), findsOneWidget);

    final codeField = find.descendant(of: find.byType(JoinCodeDialog), matching: find.byType(TextField));
    await tester.enterText(codeField, 'ZZZZZZ');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await pumpDialog(tester);
    expect(find.text('The code is wrong'), findsOneWidget);

    await tester.enterText(codeField, 'k7q3xm');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await pumpDialog(tester);

    expect(server.lastBodyOf('/api/join/approveEmail'), {'joinSecret': 'secret', 'joinCode': 'K7Q3XM'});
    expect(server.paths, isNot(contains('/api/join/reject')));
    final syncState = await syncService.getSyncState();
    expect(syncState?.url, 'http://myserver.com');
    expect(syncState?.userId, 9);
    expect(syncState?.token, 'email-token');
    await expectSuccessDialog(tester);
  });

  testScreen('ServerSyncScreen asks whether the joined account should use the purchase of this device', (tester) async {
    final server = FakeServer((request) => switch (request.path) {
          '/api/join/requestEmail' => {'joinSecret': 'secret'},
          '/api/join/approveEmail' => {'userId': 9, 'token': 'email-token'},
          '/api/user/getPurchaseIds' => {'user': 'iOS-other', 'team': null},
          _ => null,
        });
    final shop = FakeShop();
    final id = await shop.create(db.settingsDao).getOwnAppUserId();
    shop.revenueCat.grant(id, PurchaseOption.sync);
    final syncService = createSyncService(server);
    await pumpRouter(tester, syncService, routerWithPreviousScreen(), push: '/serverSync', shop: shop);

    await openJoinSelfHosted(tester);
    await tester.tap(find.text('Via email'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Email address'), 'me@example.com');
    await tester.pump();
    await tester.tap(find.text('Send code'));
    await pumpDialog(tester);
    await tester.enterText(find.descendant(of: find.byType(JoinCodeDialog), matching: find.byType(TextField)), 'K7Q3XM');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await pumpDialog(tester);

    // Asked after the success dialog, before the screen closes
    expect(find.text('Sync is set up'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'OK'));
    await tester.pumpAndSettle();
    expect(find.text('Use purchase for sync account?'), findsOneWidget);
    await tester.tap(find.text('Use'));
    await tester.pumpAndSettle();
    expect(server.lastBodyOf('/api/user/setPurchaseId'), containsPair('purchaseId', id));
    expect(server.lastBodyOf('/api/user/setPurchaseId'), containsPair('userId', 9));
    expect(find.text('Previous'), findsOneWidget);
  });

  testScreen('ServerSyncScreen uses the device name for the session', (tester) async {
    final server = FakeServer((request) => switch (request.path) {
          '/api/user/createUser' => {'userId': 5, 'token': 'new-token'},
          _ => null,
        });
    final syncService = createSyncService(server);
    final deviceName = find.widgetWithText(TextField, 'Device name');

    Future<void> createNew() async {
      await tester.tap(find.text('Create new'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Create new'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'OK'));
      await tester.pumpAndSettle();
    }

    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: syncService);
    expect(tester.widget<TextField>(deviceName).controller!.text, 'Test device');
    await tester.enterText(deviceName, ' Work laptop ');
    await createNew();
    expect(server.lastBodyOf('/api/user/createUser')?['description'], 'Work laptop');

    // The name is kept for the next session, and an empty name restores the default
    await tester.pumpWidget(const SizedBox());
    await db.syncStates.clearCredentials();
    await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: syncService);
    expect(tester.widget<TextField>(deviceName).controller!.text, 'Work laptop');
    await tester.enterText(deviceName, ' ');
    await createNew();
    expect(server.lastBodyOf('/api/user/createUser')?['description'], 'Test device');
  });

  for (final hasPreviousScreen in [true, false]) {
    testScreen('ServerSyncScreen creates a new account ${hasPreviousScreen ? 'and closes' : 'without a previous screen'}',
        (tester) async {
      final server = FakeServer((request) => switch (request.path) {
            '/api/user/createUser' => {'userId': 5, 'token': 'new-token'},
            _ => null,
          });
      final syncService = createSyncService(server);
      if (hasPreviousScreen) {
        await pumpRouter(tester, syncService, routerWithPreviousScreen(), push: '/serverSync');
      }
      else {
        await pumpScreen(tester, const ServerSyncScreen(), db: db, syncService: syncService);
      }

      await tester.tap(find.text('Create new'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Create new'));
      await tester.pumpAndSettle();

      expect((await syncService.getSyncState())?.token, 'new-token');
      if (hasPreviousScreen) {
        await expectSuccessDialog(tester, cloudSync: true);
      }
      else {
        await tester.tap(find.widgetWithText(TextButton, 'OK'));
        await tester.pumpAndSettle();
        expect(find.text('Disconnect current sync'), findsOneWidget);
      }
    });
  }

  for (final allow in [true, false]) {
    testScreen('ServerSyncScreen shows the join code, polls until approval and ${allow ? 'accepts' : 'rejects'} the request',
        (tester) async {
      var statusRequests = 0;
      final server = FakeServer((request) => switch (request.path) {
            '/api/join/request' => {'joinSecret': 'secret', 'joinCode': 'K7Q3XM'},
            '/api/join/status' =>
              ++statusRequests < 2 ? {'approved': false} : {'approved': true, 'existingDescription': 'Laptop'},
            '/api/join/accept' => {'userId': 7, 'token': 'joined'},
            _ => null,
          });
      final syncService = createSyncService(server);
      await pumpRouter(tester, syncService, routerWithPreviousScreen(), push: '/serverSync');

      await openJoinSelfHosted(tester);
      await tester.tap(find.text('Via another device'));
      await tester.pump();
      await tester.pump();

      expect(find.text('K7Q3XM'), findsOneWidget);
      expect(find.text('Enter this code on another device via Settings > Sync > Set up sync > Add device'), findsOneWidget);
      expect(server.requests.single.url.toString(), 'http://myserver.com/api/join/request');
      expect(server.lastBodyOf('/api/join/request')?['newDescription'], 'Test device');

      // Not approved on first poll, approved on second
      await tester.pump(joinStatusPollInterval);
      await tester.pump();
      expect(statusRequests, 1);
      expect(find.text('Join sync'), findsNothing);
      await tester.pump(joinStatusPollInterval);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(statusRequests, 2);
      expect(server.lastBodyOf('/api/join/status'), {'joinSecret': 'secret'});
      expect(
        find.text('"Laptop" approved your request. Do you want to use its synced data? Only continue if this is your device.'),
        findsOneWidget,
      );

      await tester.tap(find.text(allow ? 'Allow' : 'Deny'));
      await tester.pumpAndSettle();

      final syncState = await syncService.getSyncState();
      if (allow) {
        expect(server.paths, contains('/api/join/accept'));
        expect(syncState?.url, 'http://myserver.com');
        expect(syncState?.cloudSync, false);
        expect(syncState?.userId, 7);
        expect(syncState?.token, 'joined');
        expect(syncState?.enabled, true);
        await expectSuccessDialog(tester);
      }
      else {
        expect(server.paths.last, '/api/join/reject');
        expect(server.lastBodyOf('/api/join/reject'), {'joinSecret': 'secret'});
        expect(find.text('Join existing'), findsOneWidget);
        expect(syncState, isNull);
      }
    });
  }
}
