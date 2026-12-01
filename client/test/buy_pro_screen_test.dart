import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/premium_provider.dart';
import 'package:time_squirrel_client/screens/buy_pro_screen.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import 'helpers/fake_purchase_backend.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pump(WidgetTester tester, FakePurchaseBackend backend, {bool trial = false}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => db),
          purchaseBackendProvider.overrideWith((ref) => backend),
          if (trial) initialTimestampProvider.overrideWithBuild((ref, notifier) => DateTime.now().millisecondsSinceEpoch),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const BuyProScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> setUpSync({bool cloudSync = false}) => db.syncStates.saveConnection(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        userId: 42,
        userName: 'abc',
        token: 'token',
      );

  final unlock = 'Unlock Pro only for $platformName';

  testWidgets('Platform tab only offers the lifetime purchase and buys it', (tester) async {
    final backend = FakePurchaseBackend();
    await pump(tester, backend);

    expect(find.text('This platform'), findsOneWidget);
    expect(find.text(unlock), findsOneWidget);
    expect(find.text('50.00 €'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
    expect(find.text('Monthly'), findsNothing);
    expect(find.textContaining('Save'), findsNothing);
    expect(find.text('Restore purchases'), findsOneWidget);

    await tester.tap(find.text(unlock));
    await tester.pumpAndSettle();

    expect(backend.purchases, [(PurchaseScope.device, PurchasePeriod.lifetime)]);
    expect(find.textContaining('Pro is active on this device'), findsOneWidget);
    expect(find.text(unlock), findsNothing);
  });

  testWidgets('Shows the trial note only during the trial', (tester) async {
    await pump(tester, FakePurchaseBackend(), trial: true);
    expect(find.textContaining('Your trial lasts until'), findsOneWidget);
  });

  testWidgets('Hides the trial note when Pro is active', (tester) async {
    await pump(tester, FakePurchaseBackend(status: (device: true, sync: false)), trial: true);
    expect(find.textContaining('Your trial lasts until'), findsNothing);
  });

  testWidgets('Sync tab links to the sync setup when sync is not set up', (tester) async {
    await pump(tester, FakePurchaseBackend());
    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Set up sync to unlock Pro'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Set up sync'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
  });

  testWidgets('Sync tab mentions the domain of self hosted servers and buys for the sync account', (tester) async {
    await setUpSync();
    final backend = FakePurchaseBackend();
    await pump(tester, backend);
    expect(backend.ids?.sync, hashSecret('sync.example.com-42-abc'));

    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();
    expect(find.text('Only valid for devices that are synced with sync.example.com.'), findsOneWidget);
    expect(find.text('Lifetime'), findsOneWidget);
    expect(find.text('50.00 €'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Every 6 months'), findsNothing);
    expect(find.text('30.00 €'), findsOneWidget);
    expect(find.text('Save 37 %'), findsOneWidget);
    expect(find.textContaining('Save'), findsOneWidget);
    expect(find.text(unlock), findsNothing);
    // Lifetime is the first option
    expect(tester.getTopLeft(find.text('Lifetime')).dy, lessThan(tester.getTopLeft(find.text('Yearly')).dy));

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(backend.purchases, [(PurchaseScope.sync, PurchasePeriod.monthly)]);
    expect(find.textContaining('Pro is active on all synced devices'), findsOneWidget);
  });

  testWidgets('Sync tab does not mention a domain for the cloud server', (tester) async {
    await setUpSync(cloudSync: true);
    final backend = FakePurchaseBackend();
    await pump(tester, backend);
    expect(backend.ids?.sync, hashSecret('cloud-42-abc'));

    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Only valid for devices'), findsNothing);
    expect(find.text('Yearly'), findsOneWidget);
  });

  testWidgets('Restores purchases', (tester) async {
    final backend = FakePurchaseBackend(restoredStatus: (device: true, sync: false));
    await pump(tester, backend);

    await tester.tap(find.text('Restore purchases'));
    await tester.pumpAndSettle();

    expect(backend.restores, [PurchaseScope.device]);
    expect(find.text('Purchases restored'), findsOneWidget);
    expect(find.textContaining('Pro is active on this device'), findsOneWidget);
  });

  testWidgets('Without store, hides prices and asks to save the purchase id after buying', (tester) async {
    final backend = FakePurchaseBackend(canRestore: false, showsPrices: false);
    await pump(tester, backend);

    expect(find.text(unlock), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    expect(find.textContaining('completed in your browser'), findsOneWidget);

    await tester.tap(find.text(unlock));
    await tester.pumpAndSettle();
    final id = backend.ids!.device;
    expect(find.text('Save your purchase ID'), findsOneWidget);
    expect(find.descendant(of: find.byType(AlertDialog), matching: find.text(id)), findsOneWidget);

    await tester.tap(find.text('I saved it'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(id), findsOneWidget);
    expect(find.text('Restore purchases'), findsNothing);

    // Not asked again
    await pump(tester, backend);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('Without store, asks to save the purchase id of a purchase that finished while the screen was closed',
      (tester) async {
    final backend = FakePurchaseBackend(canRestore: false, status: (device: true, sync: false));
    await pump(tester, backend);
    expect(find.text('Save your purchase ID'), findsOneWidget);
  });

  testWidgets('Without store, only the platform tab restores purchases, via the purchase id of this platform',
      (tester) async {
    await setUpSync();
    final backend = FakePurchaseBackend(canRestore: false);
    final previousId = 'Android-${'ab' * 16}';
    backend.activeDeviceIds.add(previousId);
    await pump(tester, backend);
    final originalId = backend.ids!.device;

    Future<void> enter(String id) async {
      await tester.tap(find.text('Restore purchases'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), id);
      await tester.pump();
    }

    Finder restoreButton() =>
        find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TextButton, 'Restore purchases'));

    // Rejects ids of other platforms
    await enter('Windows-${'ab' * 16}');
    expect(find.text('This is not a purchase ID of Android'), findsOneWidget);
    expect(tester.widget<TextButton>(restoreButton()).onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Keeps the current id if the entered one has no purchase
    await enter('Android-${'cd' * 16}');
    await tester.tap(restoreButton());
    await tester.pumpAndSettle();
    expect(find.text('No active purchase found'), findsOneWidget);
    expect(backend.ids!.device, originalId);

    await enter(' $previousId ');
    await tester.tap(restoreButton());
    await tester.pumpAndSettle();
    expect(find.text('Purchases restored'), findsOneWidget);
    expect(backend.ids!.device, previousId);
    expect(await loadOrCreateDeviceAppUserId(db.settingsDao), previousId);
    expect(find.textContaining('Pro is active on this device'), findsOneWidget);
    // The user already knows the id
    expect(find.text('Save your purchase ID'), findsNothing);

    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();
    expect(find.text('Restore purchases'), findsNothing);
  });

  group('purchase_service', () {
    test('syncAppUserId hashes the domain of self hosted servers', () {
      expect(syncAppUserId(null), isNull);
      expect(syncAppUserId(const SyncState(url: 'https://a.com', userId: 1, token: 't')), isNull);
      expect(syncAppUserId(const SyncState(url: 'https://a.com/sync', userId: 1, userName: 'x', token: 't')), hashSecret('a.com-1-x'));
      expect(syncAppUserId(const SyncState(url: 'http://a.com:8080', userId: 1, userName: 'x', token: 't')), hashSecret('a.com:8080-1-x'));
      expect(syncAppUserId(const SyncState(url: '', cloudSync: true, userId: 1, userName: 'x', token: 't')), hashSecret('cloud-1-x'));
      // Must match getCloudAppUserId in server/src/payment.service.ts (verified with Node's crypto)
      expect(hashSecret('cloud-1-x'), '36a6ce432c3e999ac7f29006f11b054f3bf20afe0a1d60f0fad97a8230e1e68f');
    });

    test('savingPercent compares to the monthly price', () {
      const monthly = PurchasePackage(PurchasePeriod.monthly, price: 4);
      expect(savingPercent(const PurchasePackage(PurchasePeriod.yearly, price: 30), monthly), 37);
      expect(savingPercent(const PurchasePackage(PurchasePeriod.yearly, price: 48), monthly), isNull);
      expect(savingPercent(monthly, monthly), isNull);
      expect(savingPercent(const PurchasePackage(PurchasePeriod.yearly), monthly), isNull);
      expect(savingPercent(const PurchasePackage(PurchasePeriod.yearly, price: 30), null), isNull);
      expect(savingPercent(const PurchasePackage(PurchasePeriod.lifetime, price: 30), monthly), isNull);
    });

    test('isDeviceAppUserIdOfThisPlatform only accepts ids of this platform', () {
      expect(isDeviceAppUserIdOfThisPlatform('Android-${'0a' * 16}'), isTrue);
      expect(isDeviceAppUserIdOfThisPlatform('Linux-${'0a' * 16}'), isFalse);
      expect(isDeviceAppUserIdOfThisPlatform('Android-${'0a' * 15}'), isFalse);
      expect(isDeviceAppUserIdOfThisPlatform('0a' * 16), isFalse);
    });

    test('loadOrCreateDeviceAppUserId keeps the id', () async {
      final id = await loadOrCreateDeviceAppUserId(db.settingsDao);
      expect(id, matches(RegExp('^$platformName-[0-9a-f]{32}\$')));
      expect(await loadOrCreateDeviceAppUserId(db.settingsDao), id);
    });

    group('WebLinkPurchaseBackend', () {
      http.Response subscriber(Map<String, dynamic> entitlements) =>
          http.Response(jsonEncode({'subscriber': {'entitlements': entitlements}}), 200);

      final future = DateTime.now().add(const Duration(days: 10)).toUtc().toIso8601String();
      final past = DateTime.now().subtract(const Duration(days: 10)).toUtc().toIso8601String();

      test('checks the entitlements of each id via the v1 API', () async {
        final requests = <http.Request>[];
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async {
            requests.add(request);
            return request.url.path.endsWith('device')
                ? subscriber({PurchaseScope.device.entitlement: {'expires_date': future}})
                : subscriber({PurchaseScope.sync.entitlement: {'expires_date': past}});
          }),
        );
        await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
        await backend.allowStatusChecks();

        expect(await backend.loadStatus(), (device: true, sync: false));
        expect(requests.map((r) => r.url.toString()), containsAll([
          'https://api.revenuecat.com/v1/subscribers/device',
          'https://api.revenuecat.com/v1/subscribers/cloud%3A1x',
        ]));
        expect(requests.first.headers['Authorization'], 'Bearer key');
      });

      test('counts lifetime and grace periods as active', () async {
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async => request.url.path.endsWith('device')
              ? subscriber({PurchaseScope.device.entitlement: {'expires_date': null}})
              : subscriber({PurchaseScope.sync.entitlement: {'expires_date': past, 'grace_period_expires_date': future}})),
        );
        await backend.setUserIds((device: 'device', sync: 'sync'));
        await backend.allowStatusChecks();
        expect(await backend.loadStatus(), (device: true, sync: true));
      });

      test('uses the cached status of the same id while offline', () async {
        var offline = false;
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async {
            if (offline) throw http.ClientException('offline');
            return subscriber({PurchaseScope.device.entitlement: {'expires_date': future}});
          }),
        );
        await backend.setUserIds((device: 'device', sync: null));
        await backend.allowStatusChecks();
        expect(await backend.loadStatus(), (device: true, sync: false));

        offline = true;
        expect(await backend.loadStatus(), (device: true, sync: false));

        await backend.setUserIds((device: 'other', sync: null));
        expect(await backend.loadStatus(), (device: false, sync: false));
      });

      test('checks the platform purchase of another id without changing the current one', () async {
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async => request.url.path.endsWith('previous')
              ? subscriber({PurchaseScope.device.entitlement: {'expires_date': null}})
              : subscriber({})),
        );
        await backend.setUserIds((device: 'device', sync: null));
        expect(await backend.isDeviceActive('previous'), isTrue);
        expect(await backend.isDeviceActive('other'), isFalse);
        expect(backend.appUserId(PurchaseScope.device), 'device');
      });

      test('opens the web purchase link with app user id and package', () async {
        final opened = <Uri>[];
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          webLink: (scope) => scope == PurchaseScope.sync ? 'token' : 'https://pay.rev.cat/sandbox/other/',
          openUrl: (url) async {
            opened.add(url);
            return true;
          },
        );
        await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
        final packages = await backend.loadPackages(PurchaseScope.sync);
        expect(packages.map((p) => p.period), [PurchasePeriod.lifetime, PurchasePeriod.yearly, PurchasePeriod.monthly]);
        final devicePackages = await backend.loadPackages(PurchaseScope.device);
        expect(devicePackages.map((p) => p.period), [PurchasePeriod.lifetime]);

        expect(await backend.purchase(PurchaseScope.sync, packages[1]), isNull);
        expect(await backend.purchase(PurchaseScope.device, devicePackages.single), isNull);
        expect(opened.map((u) => u.toString()), [
          'https://pay.rev.cat/token/cloud%3A1x?package_id=%24rc_annual',
          'https://pay.rev.cat/sandbox/other/device?package_id=%24rc_lifetime',
        ]);
      });
    });
  });
}
