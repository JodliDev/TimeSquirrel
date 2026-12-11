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
    // The packages are shown below the list of plans
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao, ref.watch(accountAppUserIdsProvider))),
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

  Future<void> selectPlan(WidgetTester tester, String title) async {
    await tester.ensureVisible(find.text(title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> openSyncPlan(WidgetTester tester) => selectPlan(tester, 'All synced devices');

  /// Whether the plan with [title] is selected
  bool isSelected(WidgetTester tester, String title) => tester.widget<ListTile>(find.widgetWithText(ListTile, title)).selected;

  /// The saved device app user id
  Future<String> deviceId() async => (await FakeShop().create(db.settingsDao, noAccountAppUserIds).getAppUserId(AppUserIdType.device))!;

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

  testScreen('Selects the device plan without sync and marks what the other plans need', (tester) async {
    await pump(tester, FakeShop());

    expect(isSelected(tester, 'This platform'), isTrue);
    // Sync and team plan
    expect(find.text('Needs sync'), findsNWidgets(2));
    expect(find.text('Needs cloud sync'), findsOneWidget);
    expect(find.text('Active'), findsNothing);
  });

  testScreen('Selects the sync plan when sync is set up', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop());

    expect(isSelected(tester, 'All synced devices'), isTrue);
    expect(find.text('Needs sync'), findsNothing);
    expect(find.text('Needs cloud sync'), findsOneWidget);
    expect(find.text('Needs a team'), findsOneWidget);
    // The rail shows that the device plan is included
    expect(find.byIcon(Icons.done), findsOneWidget);
  });

  testScreen('Highlights the rail up to the selected plan', (tester) async {
    await setUpSync(cloudSync: true);
    await pump(tester, FakeShop());

    for (final (title, included) in [('This platform', 0), ('Cloud sync', 2), ('Whole team', 3)]) {
      await selectPlan(tester, title);
      expect(find.byIcon(Icons.done), findsNWidgets(included), reason: title);
    }
    expect(find.text('+ Cloud sync, no own server needed'), findsOneWidget);
    expect(find.text('+ For every member of your team'), findsOneWidget);
  });

  testScreen('Selects the largest active plan and marks the plans it includes', (tester) async {
    await setUpSync(cloudSync: true);
    final shop = FakeShop();
    shop.revenueCat.grant('$appUserIdTypeSync-${hashSecret('cloud-42-abc')}', PurchaseOption.cloud,
        expiry: DateTime.now().add(const Duration(days: 10)));
    // Cached by a previous check
    await shop.create(db.settingsDao, (sync: '$appUserIdTypeSync-${hashSecret('cloud-42-abc')}', team: null))
        .loadSubscriptions('$appUserIdTypeSync-${hashSecret('cloud-42-abc')}');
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

  testScreen('Fits all plans on small screens', (tester) async {
    await setUpSync();
    await pump(tester, FakeShop());
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpAndSettle();

    // Overflows would fail the test
    for (final title in ['This platform', 'Cloud sync', 'Whole team', 'All synced devices']) {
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

  testScreen('Sync plan links to the sync setup when sync is not set up', (tester) async {
    await pump(tester, FakeShop());
    await openSyncPlan(tester);

    expect(find.textContaining('Set up sync to unlock Pro'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Sync plan mentions the domain of self hosted servers and buys for the sync account', (tester) async {
    await setUpSync();
    final shop = FakeShop();
    await pump(tester, shop);
    await openSyncPlan(tester);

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

  testScreen('Sync plan does not mention a domain for the cloud server', (tester) async {
    await setUpSync(cloudSync: true);
    await pump(tester, FakeShop());
    await openSyncPlan(tester);

    expect(find.textContaining('Only valid for devices'), findsNothing);
    expect(find.text('Yearly'), findsOneWidget);
  });

  testScreen('Sync plan is included in an active cloud sync subscription', (tester) async {
    await setUpSync(cloudSync: true);
    final shop = FakeShop();
    shop.revenueCat.grant('$appUserIdTypeSync-${hashSecret('cloud-42-abc')}', PurchaseOption.cloud,
        expiry: DateTime.now().add(const Duration(days: 10)));
    await pump(tester, shop);
    await openSyncPlan(tester);

    expect(find.text('This is already included in another one of your purchases.'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testScreen('Platform plan is included in a purchase of the sync account', (tester) async {
    await setUpSync();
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

  testScreen('Without store, only the platform plan restores purchases, via the purchase id', (tester) async {
    await setUpSync();
    final shop = FakeShop(canRestore: false);
    final previousId = '$platformName-${'ab' * 16}';
    shop.revenueCat.grant(previousId, PurchaseOption.device);
    await pump(tester, shop);
    await selectPlan(tester, 'This platform');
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

    await openSyncPlan(tester);
    expect(find.text('Restore purchases'), findsNothing);
  });
}
