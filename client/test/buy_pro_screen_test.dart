import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/shop_screen.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakeShop shop) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao, ref.watch(syncAppUserIdProvider))),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ShopScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpSync({bool cloudSync = false}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        userToken: 'abc',
        token: 'token',
      );

  Future<void> openSyncTab(WidgetTester tester) async {
    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();
  }

  /// The saved device app user id
  Future<String> deviceId() async => (await FakeShop().create(db.settingsDao, null).getAppUserId(AppUserIdType.device))!;

  const deviceActive = 'Pro is active on this device';

  testScreen('Platform tab offers the lifetime purchase and buys it', (tester) async {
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

  testScreen('Shows the trial note until Pro is bought', (tester) async {
    await pump(tester, FakeShop());
    expect(find.textContaining('Subscriptions start right away'), findsOneWidget);

    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Subscriptions start right away'), findsNothing);
  });

  testScreen('Sync tab links to the sync setup when sync is not set up', (tester) async {
    await pump(tester, FakeShop());
    await openSyncTab(tester);

    expect(find.textContaining('Set up sync to unlock Pro'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Sync tab mentions the domain of self hosted servers and buys for the sync account', (tester) async {
    await setUpSync();
    final shop = FakeShop();
    await pump(tester, shop);
    await openSyncTab(tester);

    expect(find.textContaining('Unlocks Pro on all devices'), findsOneWidget);
    expect(find.text('Only valid for devices that are synced with sync.example.com.'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('30.00 €'), findsOneWidget);
    // Lifetime is the first option
    expect(tester.getTopLeft(find.text('Lifetime')).dy, lessThan(tester.getTopLeft(find.text('Yearly')).dy));

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(shop.purchases, [(PurchaseOption.sync, PurchasePackageType.monthly)]);
    expect(shop.revenueCat.entitlements.keys, ['$appUserIdTypeSync-${hashSecret('sync.example.com-42-abc')}']);
    expect(find.textContaining('Pro is active on all synced devices'), findsOneWidget);
  });

  testScreen('Sync tab does not mention a domain for the cloud server', (tester) async {
    await setUpSync(cloudSync: true);
    await pump(tester, FakeShop());
    await openSyncTab(tester);

    expect(find.textContaining('Only valid for devices'), findsNothing);
    expect(find.text('Yearly'), findsOneWidget);
  });

  testScreen('Sync tab is included in an active cloud sync subscription', (tester) async {
    await setUpSync(cloudSync: true);
    final shop = FakeShop();
    shop.revenueCat.grant('$appUserIdTypeSync-${hashSecret('cloud-42-abc')}', PurchaseOption.cloud,
        expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);
    await openSyncTab(tester);

    expect(find.text('This is already included in another one of your purchases.'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Platform tab is included in a purchase of the sync account', (tester) async {
    await setUpSync();
    final shop = FakeShop();
    await pump(tester, shop);
    await openSyncTab(tester);
    await tester.tap(find.text('Lifetime'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('This platform'));
    await tester.pumpAndSettle();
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
    final id = await deviceId();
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

  testScreen('Without store, only the platform tab restores purchases, via the purchase id', (tester) async {
    await setUpSync();
    final shop = FakeShop(canRestore: false);
    final previousId = '$platformName-${'ab' * 16}';
    shop.revenueCat.grant(previousId, PurchaseOption.device);
    await pump(tester, shop);
    final originalId = await deviceId();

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

    // Keeps the current id if the entered one has no purchase
    await restore('$platformName-${'cd' * 16}');
    expect(find.text('No active purchases were found.'), findsOneWidget);
    expect(await deviceId(), originalId);

    await restore(' $previousId ');
    expect(find.text('Your purchases were restored.'), findsOneWidget);
    expect(await deviceId(), previousId);
    expect(find.textContaining(deviceActive), findsOneWidget);
    // The user already knows the id
    expect(find.text('Save your purchase ID'), findsNothing);

    await openSyncTab(tester);
    expect(find.text('Restore purchases'), findsNothing);
  });
}
