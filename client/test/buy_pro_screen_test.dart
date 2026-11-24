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
import 'package:time_squirrel_client/providers/premium_provider.dart';
import 'package:time_squirrel_client/screens/buy_pro_screen.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

class FakePurchaseBackend extends PurchaseBackend {
  @override
  final bool canRestore;
  @override
  final bool showsPrices;
  ProStatus status;
  ProStatus restoredStatus;
  PurchaseUserIds? ids;
  final purchases = <(ProScope, ProPeriod)>[];
  final restores = <ProScope>[];

  FakePurchaseBackend({
    this.canRestore = true,
    this.showsPrices = true,
    this.status = (device: false, sync: false),
    this.restoredStatus = (device: false, sync: false),
  });

  @override
  Future<void> setUserIds(PurchaseUserIds ids) async => this.ids = ids;

  @override
  String? appUserId(ProScope scope) => scope == ProScope.device ? ids?.device : ids?.sync;

  @override
  Future<ProStatus> loadStatus() async => status;

  @override
  Future<List<ProPackage>> loadPackages(ProScope scope) async => [
        ProPackage(ProPeriod.yearly, price: showsPrices ? 30 : null, priceString: showsPrices ? '30.00 €' : null),
        ProPackage(ProPeriod.sixMonths, price: showsPrices ? 18 : null, priceString: showsPrices ? '18.00 €' : null),
        ProPackage(ProPeriod.monthly, price: showsPrices ? 4 : null, priceString: showsPrices ? '4.00 €' : null),
      ];

  @override
  Future<ProStatus?> purchase(ProScope scope, ProPackage package) async {
    purchases.add((scope, package.period));
    status = scope == ProScope.device ? (device: true, sync: status.sync) : (device: status.device, sync: true);
    return status;
  }

  @override
  Future<ProStatus> restore(ProScope scope) async {
    restores.add(scope);
    return status = restoredStatus;
  }
}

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

  Future<void> setUpSync({bool cloudSync = false}) => db.syncStates.saveSyncState(
        url: cloudSync ? null : 'https://sync.example.com',
        cloudSync: cloudSync,
        enabled: true,
        userId: 42,
        userName: 'abc',
        token: 'token',
      );

  testWidgets('Shows options with savings and buys a device subscription', (tester) async {
    final backend = FakePurchaseBackend();
    await pump(tester, backend);

    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('Every 6 months'), findsOneWidget);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('30.00 €'), findsOneWidget);
    expect(find.text('Save 37 %'), findsOneWidget);
    expect(find.text('Save 25 %'), findsOneWidget);
    expect(find.text('Restore purchases'), findsOneWidget);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();

    expect(backend.purchases, [(ProScope.device, ProPeriod.yearly)]);
    expect(find.textContaining('Pro is active on this device'), findsOneWidget);
    expect(find.text('Yearly'), findsNothing);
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
    expect(backend.ids?.sync, 'sync.example.com-42-abc');

    await tester.tap(find.text('All synced devices'));
    await tester.pumpAndSettle();
    expect(find.text('Only valid for devices that are synced with sync.example.com.'), findsOneWidget);

    await tester.tap(find.text('Monthly'));
    await tester.pumpAndSettle();
    expect(backend.purchases, [(ProScope.sync, ProPeriod.monthly)]);
    expect(find.textContaining('Pro is active on all synced devices'), findsOneWidget);
  });

  testWidgets('Sync tab does not mention a domain for the cloud server', (tester) async {
    await setUpSync(cloudSync: true);
    final backend = FakePurchaseBackend();
    await pump(tester, backend);
    expect(backend.ids?.sync, 'cloud-42-abc');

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

    expect(backend.restores, [ProScope.device]);
    expect(find.text('Purchases restored'), findsOneWidget);
    expect(find.textContaining('Pro is active on this device'), findsOneWidget);
  });

  testWidgets('Without store, hides prices and restore and shows the purchase id when active', (tester) async {
    final backend = FakePurchaseBackend(canRestore: false, showsPrices: false);
    await pump(tester, backend);

    expect(find.text('Yearly'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    expect(find.textContaining('Save'), findsNothing);
    expect(find.text('Restore purchases'), findsNothing);
    expect(find.textContaining('completed in your browser'), findsOneWidget);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle();
    expect(find.text('Purchase ID: ${backend.ids!.device}'), findsOneWidget);
  });

  group('purchase_service', () {
    test('syncAppUserId uses the domain of self hosted servers', () {
      expect(syncAppUserId(null), isNull);
      expect(syncAppUserId(const SyncState(url: 'https://a.com', userId: 1, token: 't')), isNull);
      expect(syncAppUserId(const SyncState(url: 'https://a.com/sync', userId: 1, userName: 'x', token: 't')), 'a.com-1-x');
      expect(syncAppUserId(const SyncState(url: 'http://a.com:8080', userId: 1, userName: 'x', token: 't')), 'a.com:8080-1-x');
      expect(syncAppUserId(const SyncState(url: '', cloudSync: true, userId: 1, userName: 'x', token: 't')), 'cloud-1-x');
    });

    test('savingPercent compares to the monthly price', () {
      const monthly = ProPackage(ProPeriod.monthly, price: 4);
      expect(savingPercent(const ProPackage(ProPeriod.yearly, price: 30), monthly), 37);
      expect(savingPercent(const ProPackage(ProPeriod.sixMonths, price: 24), monthly), isNull);
      expect(savingPercent(monthly, monthly), isNull);
      expect(savingPercent(const ProPackage(ProPeriod.yearly), monthly), isNull);
      expect(savingPercent(const ProPackage(ProPeriod.yearly, price: 30), null), isNull);
    });

    test('loadOrCreateDeviceAppUserId keeps the id', () async {
      final id = await loadOrCreateDeviceAppUserId(db.settingsDao);
      expect(id, hasLength(32));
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
                ? subscriber({ProScope.device.entitlement: {'expires_date': future}})
                : subscriber({ProScope.sync.entitlement: {'expires_date': past}});
          }),
        );
        await backend.setUserIds((device: 'device', sync: 'cloud:1x'));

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
              ? subscriber({ProScope.device.entitlement: {'expires_date': null}})
              : subscriber({ProScope.sync.entitlement: {'expires_date': past, 'grace_period_expires_date': future}})),
        );
        await backend.setUserIds((device: 'device', sync: 'sync'));
        expect(await backend.loadStatus(), (device: true, sync: true));
      });

      test('uses the cached status of the same id while offline', () async {
        var offline = false;
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async {
            if (offline) throw http.ClientException('offline');
            return subscriber({ProScope.device.entitlement: {'expires_date': future}});
          }),
        );
        await backend.setUserIds((device: 'device', sync: null));
        expect(await backend.loadStatus(), (device: true, sync: false));

        offline = true;
        expect(await backend.loadStatus(), (device: true, sync: false));

        await backend.setUserIds((device: 'other', sync: null));
        expect(await backend.loadStatus(), (device: false, sync: false));
      });

      test('opens the web purchase link with app user id and package', () async {
        final opened = <Uri>[];
        final backend = WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          webLink: (scope) => scope == ProScope.sync ? 'token' : 'https://pay.rev.cat/sandbox/other/',
          openUrl: (url) async {
            opened.add(url);
            return true;
          },
        );
        await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
        final packages = await backend.loadPackages(ProScope.sync);
        expect(packages.map((p) => p.period), ProPeriod.values);

        expect(await backend.purchase(ProScope.sync, packages.first), isNull);
        expect(await backend.purchase(ProScope.device, packages.last), isNull);
        expect(opened.map((u) => u.toString()), [
          'https://pay.rev.cat/token/cloud%3A1x?package_id=%24rc_annual',
          'https://pay.rev.cat/sandbox/other/device?package_id=%24rc_monthly',
        ]);
      });
    });
  });
}
