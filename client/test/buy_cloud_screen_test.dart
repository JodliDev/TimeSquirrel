import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/sync_state/sync_states.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/providers/sync_service_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  /// Paths and bodies of the requests to the server
  late List<(String, Map<String, dynamic>)> requests;

  /// What the server reports after payment/confirmCloudPayment
  late Map<String, dynamic> confirmResponse;

  final syncAppUserId = '$appUserIdTypeSync-${hashSecret('cloud-42-abc')}';

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    confirmResponse = {'isDemo': false, 'demoExpiresDate': 0};
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakeShop shop) async {
    // The packages are shown below the list of plans
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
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
          syncServiceProvider.overrideWith((ref) => syncService),
          purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao, ref.watch(accountAppUserIdsProvider))),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ShopScreen(initialPlan: PurchaseOption.cloud),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpCloudSync(CloudPaymentState payment) async {
    await db.syncStates.saveConnection(cloudSync: true, userId: 42, userToken: 'abc', token: 'token');
    await db.syncStates.saveCloudPaymentState(payment);
  }

  CloudPaymentState demo(int days) =>
      CloudPaymentState(demoExpiresDate: DateTime.now().add(Duration(days: days, minutes: -1)));

  const active = 'Cloud sync and Pro are unlocked';

  testScreen('Asks to set up cloud sync if it is not used', (tester) async {
    await db.syncStates.saveConnection(url: 'https://sync.example.com', userId: 42, userToken: 'abc', token: 'token');
    await pump(tester, FakeShop());

    expect(find.text('Set up cloud sync to unlock it.'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Shows the description and the yearly and monthly options', (tester) async {
    await setUpCloudSync(demo(5));
    await pump(tester, FakeShop());

    expect(find.textContaining('Unlocks syncing via the cloud server'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Lifetime'), findsNothing);
  });

  testScreen('Buys a subscription for the sync account and lets the server confirm it', (tester) async {
    await setUpCloudSync(demo(3));
    final shop = FakeShop();
    await pump(tester, shop);
    expect(requests, isEmpty);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.cloud, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [syncAppUserId]);
    // Syncing afterwards is skipped in tests since CLOUD_URL is not defined
    expect(requests.map((r) => r.$1), ['/api/payment/confirmCloudPayment']);
    expect(requests.first.$2, containsPair('shop', 'test'));
    expect(requests.first.$2, containsPair('userId', 42));
    expect((await db.syncStates.getCloudPaymentState()).isDemo, false);
    expect(find.textContaining(active), findsOneWidget);
    expect(find.text('Monthly'), findsNothing);
  });

  testScreen('Tells the user if the server did not find the subscription', (tester) async {
    await setUpCloudSync(demo(3));
    confirmResponse = {'isDemo': true, 'demoExpiresDate': DateTime.now().add(const Duration(days: 3)).millisecondsSinceEpoch};
    await pump(tester, FakeShop());

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be confirmed'), findsOneWidget);
    expect((await db.syncStates.getCloudPaymentState()).isDemo, true);
  });

  testScreen('Lets the server confirm an active subscription it does not know about yet when opened', (tester) async {
    await setUpCloudSync(demo(3));
    final shop = FakeShop();
    shop.revenueCat.grant(syncAppUserId, PurchaseOption.cloud, expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);

    expect(requests.map((r) => r.$1), ['/api/payment/confirmCloudPayment']);
    expect(find.textContaining(active), findsOneWidget);
  });

  testScreen('Does not contact the server if it already confirmed the subscription', (tester) async {
    await setUpCloudSync(const CloudPaymentState());
    final shop = FakeShop();
    shop.revenueCat.grant(syncAppUserId, PurchaseOption.cloud, expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);

    expect(requests, isEmpty);
    expect(find.textContaining(active), findsOneWidget);
  });

  testScreen('Confirms purchases that are finished outside of the app when returning', (tester) async {
    await setUpCloudSync(demo(3));
    await pump(tester, FakeShop(finishesInApp: false));

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(requests, isEmpty);
    expect(find.textContaining('has not been completed yet'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(requests.map((r) => r.$1), ['/api/payment/confirmCloudPayment']);
    expect(find.textContaining(active), findsOneWidget);
  });

  testScreen('Restores purchases and lets the server confirm them', (tester) async {
    await setUpCloudSync(demo(3));
    final shop = FakeShop()..restorable.add(PurchaseOption.cloud);
    await pump(tester, shop);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(shop.restores, 1);
    expect(requests.map((r) => r.$1), ['/api/payment/confirmCloudPayment']);
    expect(find.text('Your purchases were restored.'), findsOneWidget);
    expect(find.textContaining(active), findsOneWidget);
  });

  group('CloudPaymentState', () {
    final now = DateTime(2026, 1, 10, 12);

    test('counts started days of the demo', () {
      expect(CloudPaymentState(demoExpiresDate: now.add(const Duration(hours: 1))).demoDaysLeft(now), 1);
      expect(CloudPaymentState(demoExpiresDate: now.add(const Duration(days: 2))).demoDaysLeft(now), 2);
      expect(CloudPaymentState(demoExpiresDate: now.add(const Duration(days: 2, hours: 1))).demoDaysLeft(now), 3);
      expect(const CloudPaymentState().demoDaysLeft(now), isNull);
    });

    test('treats an ended demo as expired', () {
      final ended = CloudPaymentState(demoExpiresDate: now.subtract(const Duration(minutes: 1)));
      expect(ended.isExpired(now), true);
      expect(ended.isActiveDemo(now), false);
      expect(ended.isUnlocked(now), false);

      final running = CloudPaymentState(demoExpiresDate: now.add(const Duration(days: 1)));
      expect(running.isExpired(now), false);
      expect(running.isActiveDemo(now), true);

      expect(const CloudPaymentState().isUnlocked(now), true);
      expect(const CloudPaymentState(paymentExpired: true).isUnlocked(now), false);
    });
  });
}
