import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_info.dart';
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

  Future<void> pump(WidgetTester tester, FakeShop shop, {PurchaseOption? initialPlan}) async {
    setScreenSize(tester, const Size(800, 1400));
    await pumpScreen(
      tester,
      ShopScreen(initialPlan: initialPlan),
      db: db,
      syncService: createTestSyncService(db, server),
      overrides: [
        purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao)),
      ],
    );
  }

  Future<void> setUpSync({bool cloudSync = true}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        token: 'token',
      );

  Future<void> joinTeam() async {
    await db.teamStates.saveTeam(teamId: 7, permissions: null);
  }

  Future<String> ownId() => FakeShop().create(db.settingsDao).getOwnAppUserId();

  bool isSelected(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title)).selected;

  const cloudActive = 'Cloud sync and Pro are unlocked for every member of your team';

  testScreen('Can be bought without sync or a team', (tester) async {
    final shop = FakeShop();
    await pump(tester, shop, initialPlan: PurchaseOption.team);

    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsNothing);
    expect(find.widgetWithText(ElevatedButton, 'Open team'), findsNothing);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(shop.purchases, [(PurchaseOption.team, PurchasePackageType.annual)]);
    expect(shop.revenueCat.entitlements.keys, [await ownId()]);
  });

  testScreen('Is selected for team members and is bought with the own purchase id', (tester) async {
    await setUpSync();
    await joinTeam();
    final shop = FakeShop();
    await pump(tester, shop);

    expect(isSelected(tester, 'Whole team'), isTrue);
    expect(find.textContaining('Unlocks Cloud sync and Pro for every member'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.team, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [await ownId()]);
    expect(server.requests, isEmpty);
    expect(find.textContaining(cloudActive), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    // Device, sync and cloud plan
    expect(find.text('Included'), findsNWidgets(3));
  });

  testScreen('Admins are asked whether the team should use the subscription after buying it', (tester) async {
    await setUpSync();
    await db.teamStates.saveTeam(teamId: 7, permissions: const TeamPermissions(isAdmin: true));
    server.handler = (request) => request.path == '/api/team/setPurchaseId' ? {'hasTeamPayment': true} : null;
    await pump(tester, FakeShop());

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    // A team subscription can not be used by the sync account
    expect(find.text('Use purchase for sync account?'), findsNothing);
    expect(find.text('Use subscription for team?'), findsOneWidget);
    await tester.tap(find.text('Use'));
    await tester.pumpAndSettle();

    expect(server.lastBodyOf('/api/team/setPurchaseId'), containsPair('purchaseId', await ownId()));
    expect(find.text('Your team now uses your team subscription'), findsOneWidget);
  });

    testScreen('Teams of self hosted servers do not include the cloud sync', (tester) async {
    await setUpSync(cloudSync: false);
    await joinTeam();
    await pump(tester, FakeShop());

    expect(isSelected(tester, 'Whole team'), isTrue);
    // Only the device and sync plan are included
    expect(find.byIcon(Icons.done), findsNWidgets(2));
    expect(find.textContaining('Unlocks Pro for every member'), findsOneWidget);
  });

  testScreen('Shows the team subscription of the team as active', (tester) async {
    await setUpSync();
    await joinTeam();
    final shop = FakeShop();
    shop.revenueCat.grant('iOS-team', PurchaseOption.team, expiry: DateTime.now().add(const Duration(days: 10)));
    // Saved after a sync (see PurchaseSource.team)
    await db.settingsDao.saveEncryptedString(
      SettingsKey.purchaseInfo,
      PurchaseInfo(team: PurchaseSlot(appUserId: 'iOS-team')).toJsonString(),
    );
    await pump(tester, shop);

    expect(find.textContaining(cloudActive), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    expect(find.text('Monthly'), findsNothing);
  });
}
