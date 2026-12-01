import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';
import 'package:time_squirrel_client/services/sdk_purchase_backend.dart';

/// Mocks the platform channel of purchases_flutter and records which app user id the SDK used for each call
class _FakeSdk {
  String? appUserId;
  final calls = <String>[];

  static const _customerInfo = {
    'entitlements': {'all': {}, 'active': {}},
    'allPurchaseDates': {},
    'activeSubscriptions': [],
    'allPurchasedProductIdentifiers': [],
    'nonSubscriptionTransactions': [],
    'firstSeen': '2026-01-01T00:00:00Z',
    'originalAppUserId': '',
    'allExpirationDates': {},
    'requestDate': '2026-01-01T00:00:00Z',
  };

  Future<Object?> handle(MethodCall call) async {
    switch (call.method) {
      case 'setupPurchases':
        appUserId = (call.arguments as Map)['appUserId'] as String?;
        calls.add('configure $appUserId');
        return null;
      case 'getAppUserID':
        return appUserId;
      case 'logIn':
        appUserId = (call.arguments as Map)['appUserID'] as String;
        calls.add('logIn $appUserId');
        return {'customerInfo': _customerInfo, 'created': false};
      case 'getCustomerInfo':
        return _customerInfo;
      case 'syncPurchasesForResult':
        calls.add('sync $appUserId');
        return _customerInfo;
    }
    throw MissingPluginException(call.method);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('purchases_flutter');
  late AppDatabase db;
  late _FakeSdk sdk;

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    sdk = _FakeSdk();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, sdk.handle);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    await db.close();
  });

  group('SdkPurchaseBackend on store platforms', () {
    test('does not move purchases on first start without sync', () async {
      final backend = SdkPurchaseBackend('key', db.settingsDao, singleUser: true);
      await backend.setUserIds((device: 'device', sync: null));

      expect(sdk.calls, ['configure device']);
      expect(backend.appUserId(PurchaseScope.device), 'device');
      expect(backend.appUserId(PurchaseScope.sync), 'device');
    });

    test('moves purchases to the sync id when sync is set up and back when it is disconnected', () async {
      final backend = SdkPurchaseBackend('key', db.settingsDao, singleUser: true);
      await backend.setUserIds((device: 'device', sync: null));
      await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
      // Nothing changed, so nothing is moved
      await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
      await backend.setUserIds((device: 'device', sync: null));

      expect(sdk.calls, [
        'configure device',
        'logIn cloud:1x',
        'sync cloud:1x',
        'logIn device',
        'sync device',
      ]);
    });

    test('moves purchases on next start if the id changed while the app was closed', () async {
      await SdkPurchaseBackend('key', db.settingsDao, singleUser: true).setUserIds((device: 'device', sync: 'cloud:1x'));
      sdk.calls.clear();

      await SdkPurchaseBackend('key', db.settingsDao, singleUser: true).setUserIds((device: 'device', sync: null));
      expect(sdk.calls, ['configure device', 'sync device']);
    });

    test('tries again on next start if moving failed', () async {
      final backend = SdkPurchaseBackend('key', db.settingsDao, singleUser: true);
      await backend.setUserIds((device: 'device', sync: null));
      final handle = sdk.handle;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) {
        if (call.method == 'syncPurchasesForResult') throw PlatformException(code: 'offline');
        return handle(call);
      });
      await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, sdk.handle);
      sdk.calls.clear();

      await SdkPurchaseBackend('key', db.settingsDao, singleUser: true).setUserIds((device: 'device', sync: 'cloud:1x'));
      expect(sdk.calls, ['configure cloud:1x', 'sync cloud:1x']);
    });
  });

  test('SdkPurchaseBackend on web uses one id per scope and never moves purchases', () async {
    final backend = SdkPurchaseBackend('key', db.settingsDao, singleUser: false);
    await backend.setUserIds((device: 'device', sync: null));
    await backend.setUserIds((device: 'device', sync: 'cloud:1x'));
    await backend.setUserIds((device: 'device', sync: null));

    expect(sdk.calls, ['configure device']);
    expect(backend.appUserId(PurchaseScope.sync), isNull);
  });

  group('WebLinkPurchaseBackend', () {
    late List<String> requested;
    late Map<String, Object?> entitlements;
    late bool offline;

    WebLinkPurchaseBackend createBackend() => WebLinkPurchaseBackend(
          'key',
          db.settingsDao,
          client: MockClient((request) async {
            if (offline) throw http.ClientException('offline');
            requested.add(Uri.decodeComponent(request.url.pathSegments.last));
            return http.Response(jsonEncode({'subscriber': {'entitlements': entitlements}}), 200);
          }),
        );

    setUp(() {
      requested = [];
      entitlements = {};
      offline = false;
    });

    test('does not contact RevenueCat before the user started using purchases if sync is not set up', () async {
      final backend = createBackend();
      await backend.setUserIds((device: 'device', sync: null));

      expect(await backend.loadStatus(), (device: false, sync: false));
      expect(requested, isEmpty);
    });

    for (final syncId in ['cloud-1-user', 'example.com-1-user']) {
      test('checks the sync id $syncId right away, but not the device id', () async {
        final backend = createBackend();
        await backend.setUserIds((device: 'device', sync: syncId));
        entitlements = {PurchaseScope.sync.entitlement: {'expires_date': null}};

        expect(await backend.loadStatus(), (device: false, sync: true));
        expect(requested, [syncId]);
      });
    }

    test('checks all ids once the user started using purchases, also after a restart', () async {
      final backend = createBackend();
      await backend.setUserIds((device: 'device', sync: 'example.com-1-user'));

      expect(await backend.allowStatusChecks(), true);
      expect(await backend.allowStatusChecks(), false);
      await backend.loadStatus();
      expect(requested, unorderedEquals(['device', 'example.com-1-user']));

      requested.clear();
      final restarted = createBackend();
      await restarted.setUserIds((device: 'device', sync: null));
      expect(await restarted.allowStatusChecks(), false);
      await restarted.loadStatus();
      expect(requested, ['device']);
    });

    test('keeps checking known purchases and uses them while offline', () async {
      final backend = createBackend();
      await backend.setUserIds((device: 'device', sync: null));
      await backend.allowStatusChecks();
      entitlements = {PurchaseScope.device.entitlement: {'expires_date': null}};
      expect((await backend.loadStatus()).device, true);

      // Simulates a purchase made before checks needed the user's consent
      await db.settingsDao.saveBool(SettingsKey.purchaseStatusChecksAllowed, null);
      requested.clear();
      final restarted = createBackend();
      await restarted.setUserIds((device: 'device', sync: null));
      expect((await restarted.loadStatus()).device, true);
      expect(requested, ['device']);

      offline = true;
      final offlineBackend = createBackend();
      await offlineBackend.setUserIds((device: 'device', sync: null));
      expect(await offlineBackend.loadStatus(), (device: true, sync: false));
    });
  });
}
