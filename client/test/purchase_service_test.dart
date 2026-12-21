import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/purchases/purchase_info.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/purchases/revenue_cat_api.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FakeRevenueCat revenueCat;
  late List<Uri> opened;
  late bool canOpen;

  final ownIdPattern = RegExp('^$platformName-[0-9a-f]{32}\$');
  final otherOwnId = '$platformName-${'ab' * 16}';
  const userId = 'Android-user';
  const teamId = 'iOS-team';
  final future = DateTime.now().add(const Duration(days: 10));
  final past = DateTime.now().subtract(const Duration(days: 10));
  const webLinkPackage = PurchasePackage('offering', PurchasePackageType.webLink);

  WebLinkPurchaseService createService() => WebLinkPurchaseService(
        db.settingsDao,
        revenueCatApi: revenueCat,
        openUrl: (url) async {
          opened.add(url);
          return canOpen;
        },
      );

  Future<PurchaseInfo> loadInfo() async =>
      PurchaseInfo.fromJson(await db.settingsDao.loadEncryptedString(SettingsKey.purchaseInfo) ?? '{}');

  Future<void> saveInfo(PurchaseInfo info) => db.settingsDao.saveEncryptedString(SettingsKey.purchaseInfo, info.toJsonString());

  /// Saves the borrowed app user ids (normally loaded from the server after a sync)
  Future<void> borrow({String? user, String? team}) async {
    final info = await loadInfo();
    info.user.appUserId = user;
    info.team.appUserId = team;
    await saveInfo(info);
  }

  setUp(() {
    db = createTestDatabase();
    revenueCat = FakeRevenueCat();
    opened = [];
    canOpen = true;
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

  group('PurchaseInfo', () {
    test('is saved with the own and borrowed app user ids', () {
      final info = PurchaseInfo.fromJson(PurchaseInfo(
        own: PurchaseSlot(appUserId: 'own', expiryDate: 1),
        user: PurchaseSlot(appUserId: 'user'),
        team: PurchaseSlot(appUserId: 'team', expiryDate: 3),
      ).toJsonString());
      expect((info.own.appUserId, info.own.expiryDate), ('own', 1));
      expect((info.user.appUserId, info.user.expiryDate), ('user', null));
      expect((info.team.appUserId, info.team.expiryDate), ('team', 3));
    });

    test('ignores unreadable values', () {
      expect(PurchaseInfo.fromJson('not json').own.appUserId, isNull);
      expect(PurchaseInfo.fromJson('[]').own.appUserId, isNull);
    });
  });

  group('own app user id', () {
    test('is created for this platform once and kept', () async {
      final service = createService();
      final ids = await Future.wait([service.getOwnAppUserId(), service.getOwnAppUserId()]);
      expect(ids[0], matches(ownIdPattern));
      expect(ids[1], ids[0]);
      expect(await createService().getOwnAppUserId(), ids[0]);
    });

    test('can only be replaced by ids of this platform', () {
      expect(createService().isValidOwnAppUserId(otherOwnId), isTrue);
      expect(createService().isValidOwnAppUserId('Other-${'ab' * 16}'), isFalse);
    });

    test('is only replaced by an id with entitlements', () async {
      final service = createService();
      final originalId = await service.getOwnAppUserId();
      expect(await service.replaceOwnAppUserId('$platformName-${'cd' * 16}'), isEmpty);
      expect(await service.getOwnAppUserId(), originalId);

      revenueCat.grant(otherOwnId, PurchaseOption.device, expiry: past);
      revenueCat.grant(otherOwnId, PurchaseOption.sync, expiry: future);
      final active = await service.replaceOwnAppUserId(otherOwnId);
      expect(active.map((e) => e.identifier), [PurchaseOption.sync.entitlement]);
      expect(await service.getOwnAppUserId(), otherOwnId);
      expect((await loadInfo()).own.expiryDate, future.copyWith(microsecond: 0).millisecondsSinceEpoch);
    });
  });

  group('pro state', () {
    test('is unlocked by any purchase of the own app user id and uses the saved expiry while offline', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      expect(await service.checkProState(), isFalse);
      // App user ids that never had a purchase are not loaded
      expect(revenueCat.requested, isEmpty);

      revenueCat.grant(ownId, PurchaseOption.teamUnlimited, expiry: future);
      expect((await service.loadEntitlements(PurchaseSource.own)).map((e) => e.identifier), [PurchaseOption.teamUnlimited.entitlement]);
      expect((await loadInfo()).hasOwnPro, isTrue);

      revenueCat.offline = true;
      revenueCat.requested.clear();
      expect(await createService().checkProState(), isTrue);
      expect(revenueCat.requested, isEmpty);
    });

    test('does not count device purchases of other platforms', () async {
      final otherPlatformId = 'Other-${'ab' * 16}';
      await saveInfo(PurchaseInfo(own: PurchaseSlot(appUserId: otherPlatformId, expiryDate: 0)));
      revenueCat.grant(otherPlatformId, PurchaseOption.device);

      expect(await createService().checkProState(), isFalse);
      expect((await loadInfo()).own.expiryDate, isNull);
    });

    test('counts lifetime purchases for five years', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.device);
      // Saved in milliseconds
      final before = DateTime.now().copyWith(microsecond: 0);

      await service.loadEntitlements(PurchaseSource.own);

      final expiry = DateTime.fromMillisecondsSinceEpoch((await loadInfo()).own.expiryDate!);
      expect(expiry.isBefore(before.add(lifetimeDuration)), isFalse);
      expect(expiry.isAfter(DateTime.now().add(lifetimeDuration)), isFalse);
    });

    test('checks expired subscriptions again', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.device, expiry: past);
      await service.loadEntitlements(PurchaseSource.own);
      expect(await createService().checkProState(), isFalse);

      // Renewed
      revenueCat.entitlements[ownId] = [Entitlement(PurchaseOption.device.entitlement, future)];
      expect(await createService().checkProState(), isTrue);
    });

    test('is unlocked by the sync and cloud subscriptions of the sync account', () async {
      await borrow(user: userId);
      revenueCat.grant(userId, PurchaseOption.device, expiry: future);
      revenueCat.grant(userId, PurchaseOption.teamUnlimited, expiry: future);
      final service = createService();
      // Only the sync and cloud subscriptions count
      expect(await service.loadEntitlements(PurchaseSource.user), isEmpty);
      expect(await service.checkProState(), isFalse);

      revenueCat.grant(userId, PurchaseOption.cloud, expiry: future);
      expect((await service.loadEntitlements(PurchaseSource.user)).map((e) => e.identifier), [PurchaseOption.cloud.entitlement]);
      expect(await createService().checkProState(), isTrue);
      expect((await loadInfo()).hasOwnPro, isFalse);
    });

    test('is unlocked by the team subscription of the team', () async {
      await borrow(team: teamId);
      revenueCat.grant(teamId, PurchaseOption.cloud, expiry: future);
      final service = createService();
      expect(await service.loadEntitlements(PurchaseSource.team), isEmpty);

      revenueCat.grant(teamId, PurchaseOption.teamUnlimited, expiry: future);
      expect((await service.loadEntitlements(PurchaseSource.team)).map((e) => e.identifier), [PurchaseOption.teamUnlimited.entitlement]);
      expect(await createService().checkProState(), isTrue);
    });

    test('counts the team subscription for up to 5 members only for teams that are small enough', () async {
      await borrow(team: teamId);
      revenueCat.grant(teamId, PurchaseOption.team5, expiry: future);
      final service = createService();
      expect(
        (await service.loadEntitlements(PurchaseSource.team, teamMemberCount: team5MemberLimit)).map((e) => e.identifier),
        [PurchaseOption.team5.entitlement],
      );
      expect((await loadInfo()).team.memberLimit, team5MemberLimit);
      expect(await createService().checkProState(teamMemberCount: team5MemberLimit), isTrue);

      // The saved expiry does not count once the team grew
      revenueCat.requested.clear();
      expect(await createService().checkProState(teamMemberCount: team5MemberLimit + 1), isFalse);
      expect(await service.loadEntitlements(PurchaseSource.team, teamMemberCount: team5MemberLimit + 1), isEmpty);

      // Counts again without loading it once members left, and if the team size is unknown
      revenueCat.requested.clear();
      expect(await createService().checkProState(teamMemberCount: team5MemberLimit), isTrue);
      expect(await createService().checkProState(), isTrue);
      expect(revenueCat.requested, isEmpty);

      // The team subscription for any number of members is not limited
      revenueCat.grant(teamId, PurchaseOption.teamUnlimited, expiry: future);
      expect(await createService().checkProState(teamMemberCount: 50), isTrue);
      expect((await loadInfo()).team.memberLimit, isNull);
    });

    test('counts the own team subscription for up to 5 members however large the team is', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.team5, expiry: future);
      expect(await service.loadEntitlements(PurchaseSource.own, teamMemberCount: 10), isNotEmpty);
      expect(await createService().checkProState(teamMemberCount: 10), isTrue);
    });

    test('checks the borrowed app user ids if the own one expired', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.device, expiry: past);
      await service.loadEntitlements(PurchaseSource.own);
      await borrow(team: teamId);
      revenueCat.grant(teamId, PurchaseOption.teamUnlimited, expiry: future);
      await service.loadEntitlements(PurchaseSource.team);
      revenueCat.requested.clear();

      expect(await createService().checkProState(), isTrue);
      expect(revenueCat.requested, [ownId]);
    });

    test('loads the active entitlements of all sources and skips borrowed ones that cannot be loaded', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.device);
      await borrow(user: userId);
      revenueCat.grant(userId, PurchaseOption.sync, expiry: future);

      final entitlements = await service.loadActiveEntitlements();
      expect(entitlements[PurchaseSource.own]!.map((e) => e.identifier), [PurchaseOption.device.entitlement]);
      expect(entitlements[PurchaseSource.user]!.map((e) => e.identifier), [PurchaseOption.sync.entitlement]);
      expect(entitlements[PurchaseSource.team], isEmpty);

      revenueCat.offline = true;
      await expectLater(service.loadActiveEntitlements(), throwsA(isA<http.ClientException>()));
    });

    test('saves the expiry of all borrowed app user ids that are loaded at the same time', () async {
      final service = createService();
      revenueCat.grant(await service.getOwnAppUserId(), PurchaseOption.device);
      await service.saveBorrowedAppUserIds(user: userId, team: teamId);
      revenueCat.grant(userId, PurchaseOption.sync, expiry: future);
      revenueCat.grant(teamId, PurchaseOption.teamUnlimited, expiry: future);

      await service.loadActiveEntitlements();

      final info = await loadInfo();
      expect(info.user.expiryDate, future.millisecondsSinceEpoch);
      expect(info.team.expiryDate, future.millisecondsSinceEpoch);
    });

    test('keeps borrowed app user ids removed that were removed while their entitlements were loaded', () async {
      final service = createService();
      await service.saveBorrowedAppUserIds(user: userId, team: teamId);
      revenueCat.grant(teamId, PurchaseOption.teamUnlimited, expiry: future);
      revenueCat.answerGate = Completer();

      final loading = service.loadEntitlements(PurchaseSource.team);
      await pumpEventQueue();
      expect(revenueCat.requested, [teamId]);
      // E.g. the sync noticed that the user left the team
      await service.removeBorrowedAppUserIds(team: true);
      revenueCat.answerGate!.complete();
      await loading;

      final info = await loadInfo();
      expect((info.team.appUserId, info.team.expiryDate), (null, null));
      expect(info.user.appUserId, userId);
      expect(await createService().checkProState(), isFalse);
    });

    test('keeps borrowed app user ids that were saved while other entitlements were loaded', () async {
      final service = createService();
      final ownId = await service.getOwnAppUserId();
      revenueCat.grant(ownId, PurchaseOption.device, expiry: past);
      revenueCat.answerGate = Completer();

      final loading = service.loadEntitlements(PurchaseSource.own);
      await pumpEventQueue();
      await service.saveBorrowedAppUserIds(user: userId, team: null);
      revenueCat.answerGate!.complete();
      await loading;

      final info = await loadInfo();
      expect(info.user.appUserId, userId);
      expect(info.own.expiryDate, past.millisecondsSinceEpoch);
    });
  });

  group('web purchase links', () {
    test('opens the link with the own app user id and waits for the purchase', () async {
      final service = createService();
      // No sync account needed
      expect(await service.purchase(PurchaseOption.sync, webLinkPackage), PurchaseOutcome.pending);
      final ownId = await service.getOwnAppUserId();
      expect(opened.single.toString(), endsWith('/$ownId'));

      var result = await service.resumePurchase();
      expect(result.state, ResumeState.pending);
      expect(result.purchase!.appUserId, ownId);

      revenueCat.grant(ownId, PurchaseOption.sync, expiry: future);
      // Only the option of the pending purchase is checked
      expect((await service.resumePurchase(PurchaseOption.cloud)).state, ResumeState.none);
      result = await service.resumePurchase(PurchaseOption.sync);
      expect(result.state, ResumeState.finished);
      expect(result.purchase!.option, PurchaseOption.sync);
      expect(await service.checkProState(), isTrue);

      expect((await service.resumePurchase()).state, ResumeState.none);
    });

    test('keeps the pending purchase while offline', () async {
      final service = createService();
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
        jsonEncode({'appUserId': otherOwnId, 'option': 'sync', 'started': started.millisecondsSinceEpoch}),
      );
      final service = createService();

      expect((await service.resumePurchase()).state, ResumeState.expired);
      expect((await service.resumePurchase()).state, ResumeState.none);
    });

    test('discards unreadable pending purchases', () async {
      await db.settingsDao.saveString(SettingsKey.purchasePending, 'not json');
      expect((await createService().resumePurchase()).state, ResumeState.none);
    });

    test('does not keep a pending purchase if the link could not be opened', () async {
      canOpen = false;
      final service = createService();
      await expectLater(service.purchase(PurchaseOption.sync, webLinkPackage), throwsStateError);
      expect((await service.resumePurchase()).state, ResumeState.none);
    });
  });
}
