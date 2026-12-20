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

  setUp(() {
    db = createTestDatabase();
  });

  Future<void> pump(WidgetTester tester, FakeShop shop) async {
    // The packages are shown below the list of plans
    setScreenSize(tester, const Size(800, 1400));
    await pumpScreen(
      tester,
      const ShopScreen(),
      db: db,
      // Never contacts a real server
      syncService: createTestSyncService(db),
      overrides: [
        purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao)),
      ],
    );
  }

  Future<void> setUpSync({bool cloudSync = false}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        token: 'token',
      );

  Future<void> selectPlan(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> openSyncPlan(WidgetTester tester) => selectPlan(tester, 'All synced devices');

  /// Whether the plan with [title] is selected
  bool isSelected(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title)).selected;

  /// The saved own app user id
  Future<String> ownId() => FakeShop().create(db.settingsDao).getOwnAppUserId();

  const deviceActive = 'Pro is active on this device';

  testScreen('Platform plan offers the lifetime purchase and buys it', (tester) async {
    final shop = FakeShop();
    await pump(tester, shop);

    expect(find.text('This platform'), findsOneWidget);
    expect(find.textContaining('Unlocks Pro on every device'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('50.00 €'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
    expect(find.text('Restore purchases'), findsOneWidget);

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();

    expect(shop.purchases, [(PurchaseOption.device, PurchasePackageType.lifetime)]);
    expect(shop.revenueCat.entitlements.keys.single, startsWith('$platformName-'));
    expect(find.textContaining(deviceActive), findsOneWidget);
    expect(find.text('Lifetime'), findsNothing);
  });

  testScreen('Selects the device plan without sync', (tester) async {
    await pump(tester, FakeShop());

    expect(isSelected(tester, 'This platform'), isTrue);
    expect(find.text('Needs sync'), findsNothing);
    expect(find.text('Active'), findsNothing);
  });

  testScreen('Selects the sync plan when sync is set up', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop());

    expect(isSelected(tester, 'All synced devices'), isTrue);
    // The rail shows that the device plan is included
    expect(find.byIcon(Icons.done), findsOneWidget);
  });

  testScreen('Highlights the rail up to the selected plan', (tester) async {
    await setUpSync(cloudSync: true);
    await pump(tester, FakeShop());

    for (final (title, included) in [('This platform', 0), ('Cloud sync', 2), ('Team of up to 5', 3), ('Team of any size', 4)]) {
      await selectPlan(tester, title);
      expect(find.byIcon(Icons.done), findsNWidgets(included), reason: title);
    }
    expect(find.text('+ Cloud sync, no own server needed'), findsOneWidget);
    expect(find.text('+ For your team of up to 5 members'), findsOneWidget);
    expect(find.text('+ For any number of members'), findsOneWidget);
  });

  testScreen('Selects the largest active plan and marks the plans it includes', (tester) async {
    await setUpSync(cloudSync: true);
    final shop = FakeShop();
    shop.revenueCat.grant(await ownId(), PurchaseOption.cloud, expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);

    expect(isSelected(tester, 'Cloud sync'), isTrue);
    expect(find.text('Active'), findsOneWidget);
    // Device and sync plan
    expect(find.text('Included'), findsNWidgets(2));
    expect(find.byIcon(Icons.done), findsNWidgets(2));
  });

  testScreen('Marks a plan as active after buying it', (tester) async {
    await pump(tester, FakeShop());
    expect(find.text('Active'), findsNothing);

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    expect(find.text('Active'), findsOneWidget);
    expect(isSelected(tester, 'This platform'), isTrue);
  });

  testScreen('Does not mark expired purchases as active', (tester) async {
    final shop = FakeShop();
    final ownId = await shop.create(db.settingsDao).getOwnAppUserId();
    shop.revenueCat.grant(ownId, PurchaseOption.cloud, expiry: DateTime.now().subtract(const Duration(days: 1)));
    await pump(tester, shop);

    await selectPlan(tester, 'Cloud sync');
    expect(find.text('Active'), findsNothing);
    expect(find.text('Included'), findsNothing);
    expect(find.text('Monthly'), findsOneWidget);
  });

  testScreen('Fits all plans on small screens', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop());
    setScreenSize(tester, const Size(320, 640));
    await tester.pumpAndSettle();

    // Overflows would fail the test
    for (final title in ['This platform', 'Cloud sync', 'Team of up to 5', 'Team of any size', 'All synced devices']) {
      await selectPlan(tester, title);
      expect(isSelected(tester, title), isTrue);
    }
  });

  testScreen('Explains that purchases support the open source project', (tester) async {
    await pump(tester, FakeShop());

    expect(find.text('Support TimeSquirrel'), findsOneWidget);
    expect(
      find.textContaining('TimeSquirrel is open source and developed as a passion project.', findRichText: true),
      findsOneWidget,
    );
    final text = tester
        .widget<RichText>(find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().contains('open source')))
        .text;
    final links = <String?>[];
    text.visitChildren((span) {
      if (span is TextSpan && span.recognizer != null) links.add(span.text);
      return true;
    });
    expect(links, ['open source']);
  });

  testScreen('Sync plan can be bought without sync and is bought with the own purchase id', (tester) async {
    final shop = FakeShop();
    await pump(tester, shop);
    await openSyncPlan(tester);

    expect(find.textContaining('Unlocks Pro on all devices'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsNothing);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('30.00 €'), findsOneWidget);
    // Lifetime is the first option
    expect(tester.getTopLeft(find.text('Lifetime')).dy, lessThan(tester.getTopLeft(find.text('Yearly')).dy));

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(shop.purchases, [(PurchaseOption.sync, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, [await ownId()]);
    expect(find.textContaining('Pro is active on all synced devices'), findsOneWidget);
  });

  testScreen('Sync plan is included in an active cloud sync subscription', (tester) async {
    await setUpSync(cloudSync: true);
    final shop = FakeShop();
    shop.revenueCat.grant(await ownId(), PurchaseOption.cloud, expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);
    await openSyncPlan(tester);

    expect(find.text('This is already included in another one of your purchases.'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Platform plan is included in a sync purchase', (tester) async {
    final shop = FakeShop();
    await pump(tester, shop);
    await openSyncPlan(tester);
    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();

    await selectPlan(tester, 'This platform');
    expect(find.text('This is already included in another one of your purchases.'), findsOneWidget);
    expect(find.text('Lifetime'), findsNothing);
  });

  testScreen('Restores purchases via the store', (tester) async {
    final shop = FakeShop()..restorable.add(PurchaseOption.device);
    await pump(tester, shop);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(shop.restores, 1);
    expect(find.text('Your purchases were restored.'), findsOneWidget);
    expect(find.textContaining(deviceActive), findsOneWidget);
  });

  testScreen('Tells the user if there is nothing to restore', (tester) async {
    final shop = FakeShop();
    await pump(tester, shop);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(find.text('No active purchases were found.'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
  });

  testScreen('Without store, hides prices and asks to save the purchase id after buying', (tester) async {
    await pump(tester, FakeShop(canRestore: false, showsPrices: false));

    expect(find.textContaining('Unlocks Pro on every device'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    final id = await ownId();
    expect(find.text('Save your purchase ID'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(id)), findsOneWidget);

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining(deviceActive), findsOneWidget);
    // Shown on the screen as well
    expect(find.text(id), findsOneWidget);
  });

  testScreen('Detects purchases that are finished outside of the app when returning', (tester) async {
    final shop = FakeShop(canRestore: false, showsPrices: false, finishesInApp: false);
    await pump(tester, shop);

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    // The fake grants the entitlement right away, but the screen only checks again when returning
    expect(find.textContaining('has not been completed yet'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    expect(find.text('Save your purchase ID'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.textContaining(deviceActive), findsOneWidget);
    expect(find.textContaining('has not been completed yet'), findsNothing);
  });

  testScreen('Without store, only the platform plan restores purchases, via the purchase id', (tester) async {
    await setUpSync();
    final shop = FakeShop(canRestore: false);
    final previousId = '$platformName-${'ab' * 16}';
    shop.revenueCat.grant(previousId, PurchaseOption.device);
    await pump(tester, shop);
    await selectPlan(tester, 'This platform');
    final originalId = await ownId();

    Future<void> restore(String id) async {
      await tester.tap(find.text('Restore purchases'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), id);
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Restore')));
      await tester.pumpAndSettle();
    }

    // Rejects ids of other platforms
    await restore('Other-${'ab' * 16}');
    expect(find.text('This purchase ID is not valid for this device.'), findsOneWidget);
    // Errors stay until they are closed
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Keeps the current id if the entered one has no purchase
    await restore('$platformName-${'cd' * 16}');
    expect(find.text('No active purchases were found.'), findsOneWidget);
    expect(await ownId(), originalId);

    await restore(' $previousId ');
    expect(find.text('Your purchases were restored.'), findsOneWidget);
    expect(await ownId(), previousId);
    expect(find.textContaining(deviceActive), findsOneWidget);
    // The user already knows the id
    expect(find.text('Save your purchase ID'), findsNothing);

    await openSyncPlan(tester);
    expect(find.text('Restore purchases'), findsNothing);
  });
}
