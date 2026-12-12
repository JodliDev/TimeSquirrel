import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;

  /// What the server reports after team/confirmPayment
  late Map<String, dynamic> confirmAnswer;

  final cloudTeamId = '$appUserIdTypeTeam-${hashSecret('cloud-7-teamToken')}';

  setUp(() {
    db = createTestDatabase();
    confirmAnswer = {'hasTeamPayment': true, 'paymentExpiresDate': 0};
    server = FakeServer((request) => request.path == '/api/team/confirmPayment' ? confirmAnswer : null);
  });

  Future<void> pump(WidgetTester tester, FakeShop shop, {PurchaseOption? initialPlan}) async {
    setScreenSize(tester, const Size(800, 1400));
    await pumpScreen(
      tester,
      ShopScreen(initialPlan: initialPlan),
      db: db,
      syncService: createTestSyncService(db, server),
      overrides: [
        purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao, ref.watch(accountAppUserIdsProvider))),
      ],
    );
  }

  Future<void> setUpSync({bool cloudSync = true}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        userToken: 'abc',
        token: 'token',
      );

  Future<void> joinTeam() async {
    await db.teamStates.saveTeamToken('teamToken');
    await db.teamStates.saveTeam(teamId: 7, permissions: null);
  }

  bool isSelected(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title)).selected;

  const cloudActive = 'Cloud sync and Pro are unlocked for every member of your team';

  testScreen('Asks to set up sync first', (tester) async {
    await pump(tester, FakeShop(), initialPlan: PurchaseOption.team);

    expect(find.textContaining('Please enable sync first'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Asks to join a team', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop(), initialPlan: PurchaseOption.team);

    expect(find.text('Create or join a team to unlock Pro for all of its members.'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Open team'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Is selected for team members and buys for the team and lets the server confirm it', (tester) async {
    await setUpSync();
    await joinTeam();
    final shop = FakeShop();
    await pump(tester, shop);

    expect(isSelected(tester, 'Whole team'), isTrue);
    expect(find.textContaining('Unlocks Cloud sync and Pro for every member'), findsOneWidget);
    expect(find.textContaining('Only valid for the team'), findsNothing);
    expect(server.requests, isEmpty);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.team, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [cloudTeamId]);
    expect(server.paths, ['/api/team/confirmPayment']);
    expect(server.requests.first.body, containsPair('shop', 'test'));
    expect(find.textContaining(cloudActive), findsOneWidget);
    expect(find.text('Active'), findsOneWidget);
    // Device, sync and cloud plan
    expect(find.text('Included'), findsNWidgets(3));
  });

  testScreen('Tells the user if the server did not find the team subscription', (tester) async {
    await setUpSync();
    await joinTeam();
    confirmAnswer = {'hasTeamPayment': false, 'paymentExpiresDate': 0};
    await pump(tester, FakeShop());

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be confirmed'), findsOneWidget);
  });

  testScreen('Binds purchases of self hosted servers to their domain and does not contact the server', (tester) async {
    await setUpSync(cloudSync: false);
    await joinTeam();
    final shop = FakeShop();
    await pump(tester, shop);

    expect(isSelected(tester, 'Whole team'), isTrue);
    // Teams of self hosted servers do not get the cloud sync, so only the device and sync plan are included
    expect(find.byIcon(Icons.done), findsNWidgets(2));
    expect(find.textContaining('Unlocks Pro for every member'), findsOneWidget);
    expect(find.text('Only valid for the team on sync.example.com.'), findsOneWidget);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(shop.revenueCat.entitlements.keys, ['$appUserIdTypeTeam-${hashSecret('sync.example.com-7-teamToken')}']);
    expect(server.requests, isEmpty);
    expect(find.textContaining('Pro is active for every member of your team'), findsOneWidget);
  });
}
