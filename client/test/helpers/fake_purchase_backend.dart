import 'package:time_squirrel_client/services/purchase_service.dart';

/// Records purchases instead of contacting a store
class FakePurchaseBackend extends PurchaseBackend {
  @override
  final bool canRestore;
  @override
  final bool showsPrices;
  ProStatus status;
  ProStatus restoredStatus;
  PurchaseUserIds? ids;
  final purchases = <(PurchaseScope, PurchasePeriod)>[];
  final restores = <PurchaseScope>[];

  /// Device app user ids of other installations that have an active purchase of this platform
  final activeDeviceIds = <String>{};

  /// False to simulate purchases that are finished outside of the app
  bool finishesInApp;

  FakePurchaseBackend({
    this.canRestore = true,
    this.showsPrices = true,
    this.status = (device: false, sync: false),
    this.restoredStatus = (device: false, sync: false),
    this.finishesInApp = true,
  });

  @override
  String get shop => 'test';

  @override
  Future<void> setUserIds(PurchaseUserIds ids) async => this.ids = ids;

  @override
  String? appUserId(PurchaseScope scope) => scope == PurchaseScope.device ? ids?.device : ids?.sync;

  @override
  Future<ProStatus> loadStatus() async =>
      activeDeviceIds.contains(ids?.device) ? status = (device: true, sync: status.sync) : status;

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope) async => [
        for (final period in scope.periods)
          PurchasePackage(
            period,
            price: showsPrices ? _prices[period] : null,
            priceString: showsPrices ? '${_prices[period]!.toStringAsFixed(2)} €' : null,
          ),
      ];

  static const _prices = {
    PurchasePeriod.lifetime: 50.0,
    PurchasePeriod.yearly: 30.0,
    PurchasePeriod.monthly: 4.0,
  };

  @override
  Future<ProStatus?> purchase(PurchaseScope scope, PurchasePackage package) async {
    purchases.add((scope, package.period));
    status = switch (scope) {
      PurchaseScope.device => (device: true, sync: status.sync),
      PurchaseScope.sync => (device: status.device, sync: true),
      // Validated by the cloud server
      PurchaseScope.cloud => status,
    };
    return finishesInApp ? status : null;
  }

  @override
  Future<bool> isDeviceActive(String appUserId) async => activeDeviceIds.contains(appUserId);

  @override
  Future<ProStatus> restore(PurchaseScope scope) async {
    restores.add(scope);
    return status = restoredStatus;
  }
}
