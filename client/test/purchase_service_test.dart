import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/purchases/revenue_cat_api.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import 'helpers/fake_purchase_backend.dart';

void main() {
  late AppDatabase db;
  late FakeRevenueCat revenueCat;
  late List<Uri> opened;
  late bool canOpen;

  const syncId = '$appUserIdTypeSync-abc';
  const teamId = '$appUserIdTypeTeam-abc';
  final deviceIdPattern = RegExp('^$platformName-[0-9a-f]{32}\$');
  final future = DateTime.now().add(const Duration(days: 10));
  final past = DateTime.now().subtract(const Duration(days: 10));
  const webLinkPackage = PurchasePackage('offering', PurchasePackageType.webLink);

  WebLinkPurchaseService createService({String? syncAppUserId, String? teamAppUserId}) => WebLinkPurchaseService(
        db.settingsDao,
        (sync: syncAppUserId, team: teamAppUserId),
        revenueCatApi: revenueCat,
        openUrl: (url) async {
          opened.add(url);
          return canOpen;
        },
      );

  setUp(() {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    revenueCat = FakeRevenueCat();
    opened = [];
    canOpen = true;
  });

  tearDown(() async {
    await db.close();
  });

  group('RevenueCatApi', () {
    http.Response subscriber(Map<String, dynamic> entitlements) =>
        http.Response(jsonEncode({'subscriber': {'entitlements': entitlements}}), 200);

    test('requests the subscriber via the v1 API and only returns allowed entitlements', () async {
      final requests = <http.Request>[];
      final api = RevenueCatApi(
        'key',
        client: MockClient((request) async {
          requests.add(request);
          return subscriber({
            'allowed': {'expires_date': future.toUtc().toIso8601String()},
            'other': {'expires_date': null},
          });
        }),
      );

      final entitlements = await api.loadSubscriptions('a:b', ['allowed']);
      expect(entitlements.map((e) => e.identifier), ['allowed']);
      expect(requests.single.url.toString(), 'https://api.revenuecat.com/v1/subscribers/a%3Ab');
      expect(requests.single.headers['Authorization'], 'Bearer key');
    });

    test('counts lifetime and grace periods as active', () async {
      final api = RevenueCatApi(
        'key',
        client: MockClient((request) async => subscriber({
              'lifetime': {'expires_date': null},
              'grace': {
                'expires_date': past.toUtc().toIso8601String(),
                'grace_period_expires_date': future.toUtc().toIso8601String(),
              },
              'expired': {'expires_date': past.toUtc().toIso8601String()},
            })),
      );

      final entitlements = await api.loadSubscriptions('id', ['lifetime', 'grace', 'expired']);
      final active = {for (final e in entitlements) e.identifier: e.isActive};
      expect(active, {'lifetime': true, 'grace': true, 'expired': false});
      expect(entitlements.firstWhere((e) => e.identifier == 'lifetime').isLifetime, isTrue);
    });

    test('throws if the request fails', () async {
      final api = RevenueCatApi('key', client: MockClient((request) async => http.Response('', 500)));
      expect(api.loadSubscriptions('id', []), throwsA(isA<http.ClientException>()));
    });
  });

  group('app user ids', () {
    test('creates a device id of this platform once and keeps it', () async {
      final service = createService();
      final ids = await Future.wait([service.getAppUserId(AppUserIdType.device), service.getAppUserId(AppUserIdType.device)]);
      expect(ids[0], matches(deviceIdPattern));
      expect(ids[1], ids[0]);
      expect(await createService().getAppUserId(AppUserIdType.device), ids[0]);
    });

    test('uses the id of the sync account', () async {
      expect(await createService().getAppUserId(AppUserIdType.sync), isNull);
      expect(await createService(syncAppUserId: syncId).getAppUserId(AppUserIdType.sync), syncId);
    });

    test('only accepts device ids of this platform and the current sync id', () {
      final service = createService(syncAppUserId: syncId);
      expect(service.isValidAppUserId(AppUserIdType.device, '$platformName-${'0a' * 16}'), isTrue);
      expect(service.isValidAppUserId(AppUserIdType.device, 'Other-${'0a' * 16}'), isFalse);
      expect(service.isValidAppUserId(AppUserIdType.device, syncId), isFalse);
      expect(service.isValidAppUserId(AppUserIdType.sync, syncId), isTrue);
      expect(service.isValidAppUserId(AppUserIdType.sync, '$appUserIdTypeSync-other'), isFalse);
    });

    test('uses the id of the team and only accepts the current team id', () async {
      expect(await createService(syncAppUserId: syncId).getAppUserId(AppUserIdType.team), isNull);
      final service = createService(syncAppUserId: syncId, teamAppUserId: teamId);
      expect(await service.getAppUserId(AppUserIdType.team), teamId);
      expect(service.isValidAppUserId(AppUserIdType.team, teamId), isTrue);
      expect(service.isValidAppUserId(AppUserIdType.team, '$appUserIdTypeTeam-other'), isFalse);
      expect(service.isValidAppUserId(AppUserIdType.sync, teamId), isFalse);
      expect(service.isValidAppUserId(AppUserIdType.team, syncId), isFalse);
    });
  });

  group('subscriptions', () {
    test('returns only active entitlements and only saves ids that have any', () async {
      final previousId = '$platformName-${'ab' * 16}';
      revenueCat.grant(previousId, PurchaseOption.device, expiry: past);
      revenueCat.grant(previousId, PurchaseOption.sync, expiry: future);
      final service = createService();

      expect(await service.loadSubscriptions('$platformName-${'cd' * 16}'), isEmpty);
      expect(await service.getAppUserId(AppUserIdType.device), isNot('$platformName-${'cd' * 16}'));

      final active = await service.loadSubscriptions(previousId);
      expect(active.map((e) => e.identifier), [PurchaseOption.sync.entitlement]);
      expect(await service.getAppUserId(AppUserIdType.device), previousId);
    });

    test('caches the entitlements of all ids', () async {
      final deviceId = (await createService(syncAppUserId: syncId).getAppUserId(AppUserIdType.device))!;
      revenueCat.grant(deviceId, PurchaseOption.device);
      revenueCat.grant(syncId, PurchaseOption.cloud, expiry: future);
      revenueCat.grant(syncId, PurchaseOption.sync, expiry: past);
      final service = createService(syncAppUserId: syncId);
      expect(await service.loadCachedEntitlements(), isEmpty);

      await service.loadSubscriptions(deviceId);
      await service.loadSubscriptions(syncId);

      revenueCat.offline = true;
      final cached = await createService(syncAppUserId: syncId).loadCachedEntitlements();
      // Expired entitlements are ignored
      expect(cached.map((e) => e.identifier), unorderedEquals([PurchaseOption.device.entitlement, PurchaseOption.cloud.entitlement]));
      expect(cached.firstWhere((e) => e.identifier == PurchaseOption.cloud.entitlement).expiry, future.copyWith(microsecond: 0));
    });

    test('ignores cached entitlements of a sync account that is no longer used', () async {
      revenueCat.grant(syncId, PurchaseOption.cloud, expiry: future);
      await createService(syncAppUserId: syncId).loadSubscriptions(syncId);

      expect(await createService().loadCachedEntitlements(), isEmpty);
      // Another account without purchases does not replace the saved sync id
      await createService(syncAppUserId: '$appUserIdTypeSync-other').loadSubscriptions('$appUserIdTypeSync-other');
      expect(await createService(syncAppUserId: '$appUserIdTypeSync-other').loadCachedEntitlements(), isEmpty);
      expect(await createService(syncAppUserId: syncId).loadCachedEntitlements(), hasLength(1));
    });

    test('replaces the cached entitlements of an id when the id of its type changes', () async {
      final firstId = (await createService().getAppUserId(AppUserIdType.device))!;
      revenueCat.grant(firstId, PurchaseOption.device);
      await createService().loadSubscriptions(firstId);
      expect(await createService().loadCachedEntitlements(), hasLength(1));

      final otherId = '$platformName-${'ef' * 16}';
      revenueCat.grant(otherId, PurchaseOption.device, expiry: past);
      await createService().loadSubscriptions(otherId);
      expect(await createService().loadCachedEntitlements(), isEmpty);
    });

    test('checkProState uses the saved purchases while offline', () async {
      revenueCat.grant(syncId, PurchaseOption.sync, expiry: future);
      expect(await createService(syncAppUserId: syncId).checkProState(), isFalse);
      await createService(syncAppUserId: syncId).loadSubscriptions(syncId);

      revenueCat.offline = true;
      revenueCat.requested.clear();
      expect(await createService(syncAppUserId: syncId).checkProState(), isTrue);
      expect(revenueCat.requested, isEmpty);
    });

    test('a team purchase unlocks Pro only while the account is part of the team', () async {
      revenueCat.grant(teamId, PurchaseOption.team, expiry: future);
      // Purchases of other types are not accepted for team ids
      revenueCat.grant(teamId, PurchaseOption.sync, expiry: future);
      final service = createService(syncAppUserId: syncId, teamAppUserId: teamId);
      expect((await service.loadSubscriptions(teamId)).map((e) => e.identifier), [PurchaseOption.team.entitlement]);

      revenueCat.offline = true;
      expect(await createService(syncAppUserId: syncId, teamAppUserId: teamId).checkProState(), isTrue);
      expect(await createService(syncAppUserId: syncId, teamAppUserId: teamId).loadCachedEntitlements(), hasLength(1));

      // Left the team
      expect(await createService(syncAppUserId: syncId).checkProState(), isFalse);
      expect(await createService(syncAppUserId: syncId).loadCachedEntitlements(), isEmpty);
    });

    test('checkProState checks expired subscriptions again', () async {
      final deviceId = await createService().getAppUserId(AppUserIdType.device);
      revenueCat.grant(deviceId!, PurchaseOption.device, expiry: past);
      await createService().loadSubscriptions(deviceId);
      expect(await createService().checkProState(), isFalse);

      // Renewed
      revenueCat.entitlements[deviceId] = [Entitlement(PurchaseOption.device.entitlement, future)];
      expect(await createService().checkProState(), isTrue);
    });
  });

  group('web purchase links', () {
    test('opens the link with the app user id and waits for the purchase', () async {
      final service = createService(syncAppUserId: syncId);
      expect(await service.purchase(PurchaseOption.sync, webLinkPackage), PurchaseOutcome.pending);
      expect(opened.single.toString(), endsWith('/$syncId'));

      var result = await service.resumePurchase();
      expect(result.state, ResumeState.pending);
      expect(result.purchase!.appUserId, syncId);

      revenueCat.grant(syncId, PurchaseOption.sync, expiry: future);
      // Only the option of the pending purchase is checked
      expect((await service.resumePurchase(PurchaseOption.cloud)).state, ResumeState.none);
      result = await service.resumePurchase(PurchaseOption.sync);
      expect(result.state, ResumeState.finished);
      expect(result.purchase!.option, PurchaseOption.sync);
      expect(await service.checkProState(), isTrue);

      expect((await service.resumePurchase()).state, ResumeState.none);
    });

    test('keeps the pending purchase while offline', () async {
      final service = createService(syncAppUserId: syncId);
      await service.purchase(PurchaseOption.cloud, webLinkPackage);

      revenueCat.offline = true;
      expect((await service.resumePurchase()).state, ResumeState.failed);
      revenueCat.offline = false;
      expect((await service.resumePurchase()).state, ResumeState.pending);
    });

    test('discards pending purchases after the timeout', () async {
      final started = DateTime.now().subtract(pendingPurchaseTimeout + const Duration(minutes: 1));
      await db.settingsDao.saveString(
        SettingsKey.purchasePending,
        jsonEncode({'appUserId': syncId, 'option': 'sync', 'started': started.millisecondsSinceEpoch}),
      );
      final service = createService(syncAppUserId: syncId);

      expect((await service.resumePurchase()).state, ResumeState.expired);
      expect((await service.resumePurchase()).state, ResumeState.none);
    });

    test('discards unreadable pending purchases', () async {
      await db.settingsDao.saveString(SettingsKey.purchasePending, 'not json');
      expect((await createService().resumePurchase()).state, ResumeState.none);
    });

    test('does not keep a pending purchase if the link could not be opened', () async {
      canOpen = false;
      final service = createService(syncAppUserId: syncId);
      await expectLater(service.purchase(PurchaseOption.sync, webLinkPackage), throwsStateError);
      expect((await service.resumePurchase()).state, ResumeState.none);
    });

    test('throws if sync is needed but not set up', () async {
      await expectLater(createService().purchase(PurchaseOption.cloud, webLinkPackage), throwsStateError);
      expect(opened, isEmpty);
    });
  });
}
