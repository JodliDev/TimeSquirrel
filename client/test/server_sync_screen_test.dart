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
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:go_router/go_router.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/screens/server_sync_screen.dart';
import 'package:time_squirrel_client/widgets/join_code_dialog.dart';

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

  testWidgets('ServerSyncScreen manages CalDAV access entries when logged in', (tester) async {
    await db.syncStates.saveConnection(
      url: 'https://myserver.com/',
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
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);

    await pumpScreen(tester, db, syncService, const ServerSyncScreen(), premium: true);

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

  testWidgets('ServerSyncScreen searches the join code of another device and approves it after confirmation', (tester) async {
    await db.syncStates.saveConnection(
      url: 'https://myserver.com',
      userId: 42,
      token: 'valid-token',
    );
    final requests = <String, Map<String, dynamic>>{};
    final mockClient = MockClient((request) async {
      requests[request.url.path] = jsonDecode(request.body) as Map<String, dynamic>;
      final data = switch (request.url.path) {
        '/api/caldavSessions/list' => [],
        '/api/join/search' => {'newDescription': 'Pixel 8'},
        _ => null,
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    await pumpScreen(tester, db, syncService, const ServerSyncScreen());

    expect(find.text('Server sync (https://myserver.com)'), findsOneWidget);
    final addButton = find.widgetWithText(FilledButton, 'Add device');
    await tester.ensureVisible(addButton);
    await tester.tap(addButton);
    await tester.pumpAndSettle();

    // Only complete codes can be submitted
    await tester.enterText(find.byType(TextField).last, 'ab3');
    await tester.pump();
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Add')).onPressed, isNull);
    // Lower case is converted and other characters are removed
    await tester.enterText(find.byType(TextField).last, 'ab3-cd4e');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();

    expect(requests['/api/join/search'], {'userId': 42, 'token': 'valid-token', 'joinCode': 'AB3CD4'});
    expect(find.text('Do you want to give "Pixel 8" access to your synced data?'), findsOneWidget);
    expect(requests.containsKey('/api/join/approve'), false);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(requests['/api/join/approve']?['joinCode'], 'AB3CD4');
    expect(requests['/api/join/approve']?['userId'], 42);
    expect(requests['/api/join/approve']?['existingDescription'], 'Test device');
    expect(find.text('Device was added'), findsOneWidget);

    // Drift streams leave a timer behind when they are cancelled
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('ServerSyncScreen only shows the email field and disconnect button when sync is set up', (tester) async {
    final bodies = <String, Map<String, dynamic>>{};
    final mockClient = MockClient((request) async {
      bodies[request.url.toString()] = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(jsonEncode({'success': true}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Previous'))),
      GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    router.push('/serverSync');
    await tester.pumpAndSettle();

    expect(find.text('Join existing'), findsNothing);
    expect(find.text('Create new'), findsNothing);
    expect(find.text('Server sync (https://myserver.com)'), findsOneWidget);
    expect(find.text('Email address (optional)'), findsOneWidget);
    expect(find.text('Only used to restore your account or to inform you about security breaches.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), ' me@example.com ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(bodies['https://myserver.com/api/saveSyncEmail'], {'userId': 3, 'token': 'token', 'email': 'me@example.com'});
    expect((await syncService.getSyncState())?.email, 'me@example.com');

    await tester.tap(find.text('Disconnect current sync'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No data is deleted from the server'), findsOneWidget);
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();

    // The session of this device is deleted on the server
    expect(bodies['https://myserver.com/api/sessions/deleteCurrent'], {'userId': 3, 'token': 'token'});
    expect(find.text('Sync was disconnected'), findsOneWidget);
    final syncState = await syncService.getSyncState();
    expect(syncState?.hasCredentials, false);
    expect(syncState?.email, isNull);
    expect(find.text('Join existing'), findsOneWidget);
    expect(find.text('Email address (optional)'), findsNothing);

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('ServerSyncScreen disconnects even if the server can not be reached', (tester) async {
    final mockClient = MockClient((request) async => throw http.ClientException('offline'));
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');

    await pumpScreen(tester, db, syncService, const ServerSyncScreen());

    await tester.tap(find.text('Disconnect current sync'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();

    expect(find.textContaining('the server could not be reached'), findsOneWidget);
    expect((await syncService.getSyncState())?.hasCredentials, false);

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  group('ServerSyncScreen shows the cloud payment state', () {
    Future<void> unmount(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    Future<void> pumpCloud(WidgetTester tester, CloudPaymentState payment) async {
      final mockClient = MockClient((request) async => http.Response(jsonEncode({'success': true, 'data': null}), 200));
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
      await db.syncStates.saveConnection(cloudSync: true, userId: 3, userToken: 'abc', token: 'token');
      await db.syncStates.saveCloudPaymentState(payment);
      await pumpScreen(tester, db, syncService, const ServerSyncScreen());
    }

    testWidgets('with the remaining days of the trial', (tester) async {
      await pumpCloud(
        tester,
        CloudPaymentState(demoExpiresDate: DateTime.now().add(const Duration(days: 12, minutes: -1))),
      );
      expect(find.text('Your cloud sync trial ends in 12 days'), findsOneWidget);
      // Shown in its own card above the card of the connection
      final paymentCard = find.ancestor(of: find.text('Your cloud sync trial ends in 12 days'), matching: find.byType(Card));
      expect(find.descendant(of: paymentCard, matching: find.byType(TextField)), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('when it expired', (tester) async {
      await pumpCloud(tester, const CloudPaymentState(paymentExpired: true));
      expect(find.textContaining('Your cloud sync has expired'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsOneWidget);
      await unmount(tester);
    });

    testWidgets('and opens the cloud sync tab of the shop to unlock it', (tester) async {
      final mockClient = MockClient((request) async => http.Response(jsonEncode({'success': true, 'data': null}), 200));
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
      await db.syncStates.saveConnection(cloudSync: true, userId: 3, userToken: 'abc', token: 'token');
      await db.syncStates.saveCloudPaymentState(const CloudPaymentState(paymentExpired: true));
      final router = GoRouter(initialLocation: '/serverSync', routes: [
        GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
        shopRoute,
      ]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            AppDatabase.provider.overrideWith((ref) => db),
            syncServiceProvider.overrideWith((ref) => syncService),
          ],
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Unlock'));
      await tester.pumpAndSettle();

      expect(find.byType(ShopScreen), findsOneWidget);
      expect(tester.widget<ShopScreen>(find.byType(ShopScreen)).initialPlan, PurchaseOption.cloud);
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Cloud sync')).selected, isTrue);
      await unmount(tester);
    });

    testWidgets('as active when it is unlocked', (tester) async {
      await pumpCloud(tester, const CloudPaymentState());
      expect(find.textContaining('Your cloud sync'), findsNothing);
      expect(find.textContaining('Cloud sync and Pro are unlocked'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Unlock'), findsNothing);
      await unmount(tester);
    });
  });

  testWidgets('ServerSyncScreen lists the connected devices and removes another device', (tester) async {
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 42, token: 'valid-token');
    final requests = <String, Map<String, dynamic>>{};
    final mockClient = MockClient((request) async {
      requests[request.url.path] = jsonDecode(request.body) as Map<String, dynamic>;
      final data = switch (request.url.path) {
        '/api/caldavSessions/list' => [],
        '/api/sessions/list' => [
            {'sessionId': 1, 'description': 'Laptop', 'lastSync': null, 'expires': 4102444800000, 'isCurrent': 1},
            {'sessionId': 2, 'description': 'Old phone', 'lastSync': 1700000000000, 'expires': 4102444800000, 'isCurrent': 0},
          ],
        _ => null,
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    await pumpScreen(tester, db, syncService, const ServerSyncScreen());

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

    expect(requests['/api/sessions/delete'], {'userId': 42, 'token': 'valid-token', 'sessionId': 2});
    expect(find.text('Old phone'), findsNothing);

    // Drift streams leave a timer behind when they are cancelled
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('ServerSyncScreen shows an error if the email address already exists', (tester) async {
    final mockClient = MockClient((request) async => http.Response(
          jsonEncode(request.url.path == '/api/saveSyncEmail'
              ? {'success': false, 'message': 'emailAlreadyExists'}
              : {'success': true}),
          200,
        ));
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    await db.syncStates.saveConnection(url: 'https://myserver.com', userId: 3, token: 'token');

    await pumpScreen(tester, db, syncService, const ServerSyncScreen());

    await tester.enterText(find.byType(TextField), 'taken@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('This email address is already used by another account'), findsOneWidget);
    expect((await syncService.getSyncState())?.email, isNull);

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('ServerSyncScreen joins via email and lets the user correct a wrong code', (tester) async {
    final paths = <String>[];
    final bodies = <String, Map<String, dynamic>>{};
    final mockClient = MockClient((request) async {
      paths.add(request.url.path);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      bodies[request.url.path] = body;
      final response = switch (request.url.path) {
        '/api/join/requestEmail' => {'success': true, 'data': {'joinSecret': 'secret'}},
        '/api/join/approveEmail' => body['joinCode'] == 'K7Q3XM'
            ? {'success': true, 'data': {'userId': 9, 'userToken': 'email-name', 'token': 'email-token'}}
            : {'success': false, 'message': 'joinCodeWrong'},
        _ => {'success': true},
      };
      return http.Response(jsonEncode(response), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Previous'))),
      GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: MaterialApp.router(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    router.push('/serverSync');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Self hosted'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'http://myserver.com');
    await tester.pump();
    await tester.tap(find.text('Join existing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Via email'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Send code')).onPressed, isNull);
    await tester.enterText(find.widgetWithText(TextField, 'Email address'), 'me@example.com');
    await tester.pump();
    await tester.tap(find.text('Send code'));
    await pumpDialog(tester);

    expect(bodies['/api/join/requestEmail'], {'email': 'me@example.com', 'newDescription': 'Test device'});
    expect(find.text('Enter the code that was just sent to me@example.com.'), findsOneWidget);

    await tester.enterText(find.descendant(of: find.byType(JoinCodeDialog), matching: find.byType(TextField)), 'ZZZZZZ');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await pumpDialog(tester);
    expect(find.text('The code is wrong'), findsOneWidget);

    await tester.enterText(find.descendant(of: find.byType(JoinCodeDialog), matching: find.byType(TextField)), 'k7q3xm');
    await tester.pump();
    await tester.tap(find.text('Connect'));
    await pumpDialog(tester);

    expect(bodies['/api/join/approveEmail'], {'joinSecret': 'secret', 'joinCode': 'K7Q3XM'});
    expect(paths, isNot(contains('/api/join/reject')));
    final syncState = await syncService.getSyncState();
    expect(syncState?.url, 'http://myserver.com');
    expect(syncState?.userId, 9);
    expect(syncState?.userToken, 'email-name');
    expect(syncState?.token, 'email-token');

    syncService.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  for (final allow in [true, false]) {
    testWidgets('ServerSyncScreen shows the join code, polls until approval and ${allow ? 'accepts' : 'rejects'} the request',
        (tester) async {
      var statusRequests = 0;
      final paths = <String>[];
      final bodies = <String, Map<String, dynamic>>{};
      final mockClient = MockClient((request) async {
        paths.add(request.url.path);
        bodies[request.url.toString()] = jsonDecode(request.body) as Map<String, dynamic>;
        final data = switch (request.url.path) {
          '/api/join/request' => {'joinSecret': 'secret', 'joinCode': 'K7Q3XM'},
          '/api/join/status' => ++statusRequests < 2 ? {'approved': false} : {'approved': true, 'existingDescription': 'Laptop'},
          '/api/join/accept' => {'userId': 7, 'userToken': 'joined-name', 'token': 'joined'},
          _ => null,
        };
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      });
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false, getDeviceName: testDeviceName);
      final router = GoRouter(routes: [
        GoRoute(path: '/', builder: (_, __) => const Scaffold(body: Text('Previous'))),
        GoRoute(path: '/serverSync', builder: (_, __) => const ServerSyncScreen()),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            AppDatabase.provider.overrideWith((ref) => db),
            syncServiceProvider.overrideWith((ref) => syncService),
          ],
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      router.push('/serverSync');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Self hosted'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'http://myserver.com');
      await tester.pump();
      await tester.tap(find.text('Join existing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Via another device'));
      await tester.pump();
      await tester.pump();

      expect(find.text('K7Q3XM'), findsOneWidget);
      expect(find.text('Enter this code on another device via Settings > Sync > Set up sync > Add device'), findsOneWidget);
      expect(bodies['http://myserver.com/api/join/request']?['newDescription'], 'Test device');

      // Not approved on first poll, approved on second
      await tester.pump(joinStatusPollInterval);
      await tester.pump();
      expect(statusRequests, 1);
      expect(find.text('Join sync'), findsNothing);
      await tester.pump(joinStatusPollInterval);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(statusRequests, 2);
      expect(bodies['http://myserver.com/api/join/status'], {'joinSecret': 'secret'});
      expect(
        find.text('"Laptop" approved your request. Do you want to use its synced data? Only continue if this is your device.'),
        findsOneWidget,
      );

      await tester.tap(find.text(allow ? 'Allow' : 'Deny'));
      await tester.pumpAndSettle();

      final syncState = await syncService.getSyncState();
      if (allow) {
        expect(paths, contains('/api/join/accept'));
        expect(syncState?.url, 'http://myserver.com');
        expect(syncState?.cloudSync, false);
        expect(syncState?.userId, 7);
        expect(syncState?.userToken, 'joined-name');
        expect(syncState?.token, 'joined');
        expect(syncState?.enabled, true);
      } else {
        expect(paths.last, '/api/join/reject');
        expect(bodies['http://myserver.com/api/join/reject'], {'joinSecret': 'secret'});
        expect(find.text('Join existing'), findsOneWidget);
        expect(syncState, isNull);
      }

      syncService.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }
}
