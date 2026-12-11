import 'package:http/http.dart' as http;
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/purchases/revenue_cat_api.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

/// Keeps the entitlements of each app user id in memory instead of asking RevenueCat
class FakeRevenueCat extends RevenueCatApi {
  /// Entitlements (active or expired) by app user id
  final entitlements = <String, List<Entitlement>>{};

  /// App user ids that were requested
  final requested = <String>[];

  bool offline = false;

  FakeRevenueCat() : super('key');

  void grant(String appUserId, PurchaseOption option, {DateTime? expiry}) =>
      entitlements.putIfAbsent(appUserId, () => []).add(Entitlement(option.entitlement, expiry));

  @override
  Future<List<Entitlement>> loadSubscriptions(String appUserId, List<String> allowedEntitlements) async {
    requested.add(appUserId);
    if (offline) throw http.ClientException('offline');
    return [
      for (final entitlement in entitlements[appUserId] ?? <Entitlement>[])
        if (allowedEntitlements.contains(entitlement.identifier)) entitlement,
    ];
  }
}

/// State of a fake store that is shared by all [FakePurchaseService]s created by [create]
/// (a new service is created whenever the sync account changes)
class FakeShop {
  final bool canRestore;
  final bool showsPrices;

  /// False to simulate purchases that are finished outside of the app (e.g. via web purchase links)
  bool finishesInApp;

  final revenueCat = FakeRevenueCat();
  final purchases = <(PurchaseOption, PurchasePackageType)>[];
  int restores = 0;

  /// Options that are found by [PurchaseService.restore] for the app user ids of their type
  final restorable = <PurchaseOption>[];

  FakeShop({this.canRestore = true, this.showsPrices = true, this.finishesInApp = true});

  PurchaseService create(SettingsDao settingsDao, AccountAppUserIds accountAppUserIds) =>
      FakePurchaseService(settingsDao, accountAppUserIds, this);

  static List<PurchasePackage> packages(PurchaseOption option, {bool showsPrices = true}) {
    final types = switch (option) {
      PurchaseOption.device => [PurchasePackageType.lifetime],
      PurchaseOption.sync => [PurchasePackageType.lifetime, PurchasePackageType.annual, PurchasePackageType.monthly],
      PurchaseOption.cloud || PurchaseOption.team => [PurchasePackageType.annual, PurchasePackageType.monthly],
    };
    return [
      for (final type in types)
        PurchasePackage(type.name, type, price: showsPrices ? '${_prices[type]!.toStringAsFixed(2)} €' : null),
    ];
  }

  static const _prices = {
    PurchasePackageType.lifetime: 50.0,
    PurchasePackageType.annual: 30.0,
    PurchasePackageType.monthly: 4.0,
  };
}

class FakePurchaseService extends PurchaseService {
  final FakeShop fake;

  FakePurchaseService(super.settingsDao, super.accountAppUserIds, this.fake) : super(revenueCatApi: fake.revenueCat);

  @override
  bool get canRestore => fake.canRestore;

  @override
  bool get showsPrices => fake.showsPrices;

  @override
  String get shop => 'test';

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async =>
      FakeShop.packages(option, showsPrices: fake.showsPrices);

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) async {
    fake.purchases.add((option, package.type));
    final lifetime = package.type == PurchasePackageType.lifetime;
    fake.revenueCat.grant(appUserId, option, expiry: lifetime ? null : DateTime.now().add(const Duration(days: 30)));
    return fake.finishesInApp ? PurchaseOutcome.finished : PurchaseOutcome.pending;
  }

  @override
  Future<bool> restore() async {
    fake.restores++;
    var found = false;
    for (final option in fake.restorable) {
      final appUserId = await getAppUserId(option.appUserIdType);
      if (appUserId == null) continue;
      fake.revenueCat.grant(appUserId, option);
      if ((await loadSubscriptions(appUserId)).isNotEmpty) found = true;
    }
    return found;
  }
}
