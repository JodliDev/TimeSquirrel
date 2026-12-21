import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/purchases/purchase_info.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/account_service.dart';
import 'package:time_squirrel_client/services/purchase_id_service.dart';
import 'package:time_squirrel_client/services/sync_service.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/fake_server.dart';
import 'helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;
  late FakeShop shop;
  late int purchaseIdChanges;

  /// What the server answers
  late int purchaseIdVersion;
  late Map<String, dynamic> purchaseIds;
  int? teamId;

  final future = DateTime.now().add(const Duration(days: 10));

  setUp(() async {
    db = createTestDatabase();
    shop = FakeShop();
    purchaseIdChanges = 0;
    purchaseIdVersion = 1;
    purchaseIds = {'user': 'Android-user', 'team': 'iOS-team'};
    teamId = null;
    server = FakeServer((request) => switch (request.path) {
          '/api/sync' => {
              'updates': <String, dynamic>{},
              'deletions': <dynamic>[],
              'cursor': 1,
              'teamId': teamId,
              'permissions': null,
              'purchaseIdVersion': purchaseIdVersion,
            },
          '/api/user/getPurchaseIds' => purchaseIds,
          '/api/team/getJoinInfo' => {'updates': <String, dynamic>{}, 'deletions': <dynamic>[]},
          '/api/user/setPurchaseId' => {'isDemo': false, 'demoExpiresDate': 0},
          '/api/team/setPurchaseId' => {'hasTeamPayment': true, 'paymentExpiresDate': 0},
          _ => null,
        });
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 42, token: 'token');
  });

  PurchaseIdService createPurchaseIds() => PurchaseIdService(
        db: db,
        server: server.createServerClient(),
        purchaseService: shop.create(db.settingsDao),
        onPurchaseIdsChanged: () => purchaseIdChanges++,
      );

  SyncService createService() {
    final service = SyncService(
      db: db,
      server: server.createServerClient(),
      autoInit: false,
      purchaseIds: createPurchaseIds(),
    );
    addTearDown(service.dispose);
    return service;
  }

  AccountService createAccountService() => AccountService(
        db: db,
        server: server.createServerClient(),
        purchaseIds: createPurchaseIds(),
        getDeviceName: testDeviceName,
      );

  Future<PurchaseInfo> loadInfo() async =>
      PurchaseInfo.fromJson(await db.settingsDao.loadEncryptedString(SettingsKey.purchaseInfo) ?? '{}');

  Future<void> sync(SyncService service) async {
    final result = await service.sync();
    expect(result.success, isTrue, reason: result.message);
  }

  int getPurchaseIdsRequests() => server.paths.where((path) => path == '/api/user/getPurchaseIds').length;

  group('borrowed purchase ids', () {
    test('are loaded when the version changes and checked by the next pro check', () async {
      final service = createService();
      await sync(service);

      expect(getPurchaseIdsRequests(), 1);
      final info = await loadInfo();
      expect((info.user.appUserId, info.team.appUserId), ('Android-user', 'iOS-team'));
      // Loaded from RevenueCat by the next check
      expect((info.user.expiryDate, info.team.expiryDate), (0, 0));
      expect(await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion), 1);
      expect(purchaseIdChanges, 1);

      shop.revenueCat.grant('iOS-team', PurchaseOption.teamUnlimited, expiry: future);
      expect(await shop.create(db.settingsDao).checkProState(), isTrue);
    });

    test('are not loaded again while the version stays the same', () async {
      final service = createService();
      await sync(service);
      await sync(service);
      expect(getPurchaseIdsRequests(), 1);

      purchaseIdVersion = 2;
      purchaseIds = {'user': null, 'team': 'iOS-team'};
      await sync(service);
      expect(getPurchaseIdsRequests(), 2);
      final info = await loadInfo();
      expect((info.user.appUserId, info.user.expiryDate), (null, null));
      expect(info.team.appUserId, 'iOS-team');
      expect(purchaseIdChanges, 2);
    });

    test('are not loaded while the own purchase id unlocks Pro', () async {
      final ownId = await shop.create(db.settingsDao).getOwnAppUserId();
      shop.revenueCat.grant(ownId, PurchaseOption.teamUnlimited, expiry: future);
      await shop.create(db.settingsDao).loadEntitlements(PurchaseSource.own);

      await sync(createService());

      expect(getPurchaseIdsRequests(), 0);
      expect(await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion), isNull);
    });

    test('are loaded again with the next sync if they could not be loaded', () async {
      final handler = server.handler!;
      server.handler = (request) =>
          request.path == '/api/user/getPurchaseIds' ? const FakeServerError('errorUnknown') : handler(request);
      final service = createService();
      await sync(service);
      expect(await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion), isNull);

      server.handler = handler;
      await sync(service);
      expect((await loadInfo()).user.appUserId, 'Android-user');
    });

    test('of the team are removed when leaving the team', () async {
      teamId = 7;
      final service = createService();
      await sync(service);
      expect((await loadInfo()).team.appUserId, 'iOS-team');

      // Left the team. The server increments the version only if the team had a purchase id
      teamId = null;
      purchaseIds = {'user': 'Android-user', 'team': null};
      await sync(service);

      final info = await loadInfo();
      expect(info.team.appUserId, isNull);
      expect(info.user.appUserId, 'Android-user');
      // Loaded again, since the saved version was removed
      expect(getPurchaseIdsRequests(), 2);
    });

    test('are removed when disconnecting', () async {
      final service = createService();
      await sync(service);

      await createAccountService().disconnect();

      final info = await loadInfo();
      expect((info.user.appUserId, info.team.appUserId), (null, null));
      expect(await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion), isNull);
      expect(purchaseIdChanges, 2);
    });

    test('are removed when the session is not valid anymore', () async {
      final service = createService();
      await sync(service);
      final handler = server.handler!;
      server.handler = (request) =>
          request.path == '/api/sync' ? const FakeServerError('errorNoPermission', statusCode: 401) : handler(request);

      await service.sync();

      final info = await loadInfo();
      expect((info.user.appUserId, info.team.appUserId), (null, null));
    });

    test('are removed when another account is connected', () async {
      final service = createService();
      await sync(service);

      await createAccountService().saveCredentials((userId: 43, token: 'token2', payment: const CloudPaymentState()),
          url: 'http://testserver.com');

      final info = await loadInfo();
      expect((info.user.appUserId, info.team.appUserId), (null, null));
      expect(await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion), isNull);
    });

    test('are ignored for servers without purchase id version', () async {
      final handler = server.handler!;
      server.handler = (request) {
        final answer = handler(request);
        return request.path == '/api/sync' ? ({...answer as Map<String, dynamic>}..remove('purchaseIdVersion')) : answer;
      };
      await sync(createService());
      expect(getPurchaseIdsRequests(), 0);
    });
  });

  group('setting purchase ids', () {
    test('sends the purchase id and shop of the account and saves the payment state of the cloud server', () async {
      await db.syncStates.saveConnection(cloudSync: true, userId: 42, token: 'token');
      await db.syncStates.saveCloudPaymentState(
        CloudPaymentState(demoExpiresDate: DateTime.now().add(const Duration(days: 3))),
      );
      final service = createPurchaseIds();

      await service.setPurchaseId((await db.syncStates.getSyncState())!, 'Android-own', 'android');

      expect(server.lastBodyOf('/api/user/setPurchaseId'), containsPair('purchaseId', 'Android-own'));
      expect(server.lastBodyOf('/api/user/setPurchaseId'), containsPair('shop', 'android'));
      expect((await db.syncStates.getCloudPaymentState()).isDemo, isFalse);
    });

    test('only sends the purchase id to self hosted servers', () async {
      server.handler = (request) => null;
      final service = createPurchaseIds();
      await service.setPurchaseId((await db.syncStates.getSyncState())!, 'Android-own', 'android');
      expect(server.paths, ['/api/user/setPurchaseId']);
    });

    test('sends the purchase id of the team', () async {
      final service = createPurchaseIds();

      expect(await service.setTeamPurchaseId((await db.syncStates.getSyncState())!, 'Android-own', 'android'), isTrue);
      expect(server.lastBodyOf('/api/team/setPurchaseId'), containsPair('purchaseId', 'Android-own'));

      server.handler = (request) => null;
      expect(await service.setTeamPurchaseId((await db.syncStates.getSyncState())!, 'Android-own', 'android'), isNull);
    });
  });
}
