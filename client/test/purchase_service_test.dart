import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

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
}
