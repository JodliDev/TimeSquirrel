import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;

  setUp(() {
    db = createTestDatabase();
    server = FakeServer((request) => null);
  });

  Future<void> pump(WidgetTester tester, FakeShop shop) async {
    // The packages are shown below the list of plans
    setScreenSize(tester, const Size(800, 1400));
    await pumpScreen(
      tester,
      const ShopScreen(initialPlan: PurchaseOption.cloud),
      db: db,
      syncService: createTestSyncService(db, server),
      overrides: [
        purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao)),
      ],
    );
  }

  Future<void> setUpCloudSync(CloudPaymentState payment) async {
    await db.syncStates.saveConnection(cloudSync: true, userId: 42, token: 'token');
    await db.syncStates.saveCloudPaymentState(payment);
  }

  CloudPaymentState demo(int days) =>
      CloudPaymentState(demoExpiresDate: DateTime.now().add(Duration(days: days, minutes: -1)));

  Future<String> ownId() => FakeShop().create(db.settingsDao).getOwnAppUserId();

  const active = 'Cloud sync and Pro are unlocked';

  testScreen('Shows the description and the yearly and monthly options', (tester) async {
    await setUpCloudSync(demo(5));
    await pump(tester, FakeShop());

    expect(find.textContaining('Unlocks syncing via the cloud server'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Lifetime'), findsNothing);
  });

  testScreen('Can be bought without cloud sync and is bought with the own purchase id', (tester) async {
    await db.syncStates.saveConnection(url: 'https://sync.example.com', userId: 42, token: 'token');
    final shop = FakeShop();
    await pump(tester, shop);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsNothing);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.cloud, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [await ownId()]);
    // Offered to the sync account, which is not required
    expect(find.text('Use purchase for sync account?'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(server.paths, ['/api/getPurchaseIds']);
    expect(find.textContaining(active), findsOneWidget);
    expect(find.text('Monthly'), findsNothing);
  });

  group('After buying, the cloud account', () {
    Future<void> buy(WidgetTester tester) async {
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
    }

    testScreen('can use the purchase, which unlocks it on the server', (tester) async {
      await setUpCloudSync(demo(3));
      server.handler = (request) => switch (request.path) {
            '/api/getPurchaseIds' => {'user': 'iOS-other', 'team': null},
            '/api/setPurchaseId' => {'isDemo': false, 'demoExpiresDate': 0},
            _ => null,
          };
      await pump(tester, FakeShop());
      await buy(tester);

      expect(find.text('Use purchase for sync account?'), findsOneWidget);
      // Replacing the purchase of another account locks that account on the cloud server
      expect(find.textContaining('cannot use the cloud sync anymore'), findsOneWidget);
      await tester.tap(find.text('Use'));
      await tester.pumpAndSettle();

      expect(server.lastBodyOf('/api/setPurchaseId'), {
        'userId': 42,
        'token': 'token',
        'purchaseId': await ownId(),
        'shop': FakeShop().create(db.settingsDao).shop,
      });
      expect(find.text('Your sync account now uses your purchase'), findsOneWidget);
      expect((await db.syncStates.getCloudPaymentState()).isDemo, isFalse);
    });

    testScreen('is not asked if it uses the purchase already', (tester) async {
      await setUpCloudSync(demo(3));
      final id = await ownId();
      server.handler = (request) => request.path == '/api/getPurchaseIds' ? {'user': id, 'team': null} : null;
      await pump(tester, FakeShop());
      await buy(tester);

      expect(find.text('Use purchase for sync account?'), findsNothing);
      expect(server.paths, isNot(contains('/api/setPurchaseId')));
    });

    testScreen('shows the error of the server', (tester) async {
      await setUpCloudSync(demo(3));
      server.handler = (request) =>
          request.path == '/api/setPurchaseId' ? const FakeServerError('purchaseIdUsedByTeam') : null;
      await pump(tester, FakeShop());
      await buy(tester);

      await tester.tap(find.text('Use'));
      await tester.pumpAndSettle();
      expect(find.textContaining('This purchase is used by a team'), findsOneWidget);
    });
  });

  testScreen('Detects purchases that are finished outside of the app when returning', (tester) async {
    await setUpCloudSync(demo(3));
    await pump(tester, FakeShop(finishesInApp: false));

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(find.textContaining('has not been completed yet'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.textContaining(active), findsOneWidget);
  });

  testScreen('Restores purchases', (tester) async {
    await setUpCloudSync(demo(3));
    final shop = FakeShop()..restorable.add(PurchaseOption.cloud);
    await pump(tester, shop);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(shop.restores, 1);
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
