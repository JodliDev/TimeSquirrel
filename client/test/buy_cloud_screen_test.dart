import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/sync_state/sync_states.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/premium_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/screens/buy_cloud_screen.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

import 'helpers/fake_purchase_backend.dart';

void main() {
  late AppDatabase db;

  /// Bodies of the requests to the server, by path
  late List<(String, Map<String, dynamic>)> requests;

  /// What the server reports after payment/confirmCloudPayment
  late Map<String, dynamic> confirmResponse;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    confirmResponse = {'isDemo': false, 'demoExpiresDate': 0};
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakePurchaseBackend backend) async {
    final client = MockClient((request) async {
      requests.add((request.url.path, jsonDecode(request.body) as Map<String, dynamic>));
      final data = request.url.path == '/api/payment/confirmCloudPayment' ? confirmResponse : null;
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });
    final syncService = SyncService(db: db, web: WebService(client: client), autoInit: false);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          purchaseBackendProvider.overrideWith((ref) => backend),
          syncServiceProvider.overrideWith((ref) => syncService),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const BuyCloudScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpCloudSync(CloudPaymentState payment) async {
    await db.syncStates.saveConnection(cloudSync: true, userId: 42, userName: 'abc', token: 'token');
    await db.syncStates.saveCloudPaymentState(payment);
  }

  CloudPaymentState demo(int days) =>
      CloudPaymentState(isDemo: true, demoExpiresDate: DateTime.now().add(Duration(days: days, minutes: -1)));

  testWidgets('Asks to set up cloud sync if it is not used', (tester) async {
    await db.syncStates.saveConnection(url: 'https://sync.example.com', userId: 42, userName: 'abc', token: 'token');
    await pump(tester, FakePurchaseBackend());

    expect(find.text('Set up cloud sync to unlock it.'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testWidgets('Shows the remaining trial days and the yearly and monthly options', (tester) async {
    await setUpCloudSync(demo(5));
    await pump(tester, FakePurchaseBackend());

    expect(find.text('Your cloud sync trial ends in 5 days'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Every 6 months'), findsNothing);
    expect(find.text('Lifetime'), findsNothing);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Save 37 %'), findsOneWidget);
  });

  testWidgets('Shows when the cloud sync expired', (tester) async {
    await setUpCloudSync(const CloudPaymentState(paymentExpired: true));
    await pump(tester, FakePurchaseBackend());

    expect(find.textContaining('Your cloud sync has expired'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
  });

  testWidgets('Buys a subscription for the sync account and lets the server confirm it', (tester) async {
    await setUpCloudSync(demo(3));
    final backend = FakePurchaseBackend();
    await pump(tester, backend);
    expect(backend.ids?.sync, hashSecret('cloud-42-abc'));

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(backend.purchases, [(PurchaseScope.cloud, PurchasePeriod.monthly)]);
    // Syncing afterwards is skipped in tests since CLOUD_URL is not defined
    expect(requests.map((r) => r.$1), ['/api/payment/confirmCloudPayment']);
    expect(requests.first.$2, containsPair('shop', 'test'));
    expect(requests.first.$2, containsPair('userId', 42));
    expect((await db.syncStates.getCloudPaymentState()).isDemo, false);
    expect(find.textContaining('Cloud sync and Pro are unlocked'), findsOneWidget);
    expect(find.textContaining('trial'), findsNothing);
    expect(find.text('Monthly'), findsNothing);
  });

  testWidgets('Tells the user if the server did not find the subscription', (tester) async {
    await setUpCloudSync(demo(3));
    confirmResponse = {'isDemo': true, 'demoExpiresDate': DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch};
    await pump(tester, FakePurchaseBackend());

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be confirmed'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
  });

  testWidgets('Confirms purchases that are finished outside of the app when returning', (tester) async {
    await setUpCloudSync(demo(3));
    await pump(tester, FakePurchaseBackend(finishesInApp: false));

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(requests.first.$1, '/api/payment/confirmCloudPayment');
    expect(find.textContaining('Cloud sync and Pro are unlocked'), findsOneWidget);
  });

  testWidgets('Restores purchases and lets the server confirm them', (tester) async {
    await setUpCloudSync(demo(3));
    final backend = FakePurchaseBackend();
    await pump(tester, backend);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(backend.restores, [PurchaseScope.cloud]);
    expect(requests.first.$1, '/api/payment/confirmCloudPayment');
    expect(find.text('Purchases restored'), findsOneWidget);
  });

  group('CloudPaymentState', () {
    final now = DateTime(2026, 1, 10, 12);

    test('counts started days of the demo', () {
      expect(CloudPaymentState(isDemo: true, demoExpiresDate: now.add(const Duration(hours: 1))).demoDaysLeft(now), 1);
      expect(CloudPaymentState(isDemo: true, demoExpiresDate: now.add(const Duration(days: 2))).demoDaysLeft(now), 2);
      expect(CloudPaymentState(isDemo: true, demoExpiresDate: now.add(const Duration(days: 2, hours: 1))).demoDaysLeft(now), 3);
      expect(const CloudPaymentState(isDemo: true).demoDaysLeft(now), isNull);
    });

    test('treats an ended demo as expired', () {
      final ended = CloudPaymentState(isDemo: true, demoExpiresDate: now.subtract(const Duration(minutes: 1)));
      expect(ended.isExpired(now), true);
      expect(ended.isActiveDemo(now), false);
      expect(ended.isUnlocked(now), false);

      final running = CloudPaymentState(isDemo: true, demoExpiresDate: now.add(const Duration(days: 1)));
      expect(running.isExpired(now), false);
      expect(running.isActiveDemo(now), true);

      expect(const CloudPaymentState().isUnlocked(now), true);
      expect(const CloudPaymentState(paymentExpired: true).isUnlocked(now), false);
    });
  });
}
