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
  Future<ProStatus> loadStatus() async => status;

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope) async => [
        PurchasePackage(PurchasePeriod.yearly, price: showsPrices ? 30 : null, priceString: showsPrices ? '30.00 €' : null),
        PurchasePackage(PurchasePeriod.sixMonths, price: showsPrices ? 18 : null, priceString: showsPrices ? '18.00 €' : null),
        PurchasePackage(PurchasePeriod.monthly, price: showsPrices ? 4 : null, priceString: showsPrices ? '4.00 €' : null),
      ];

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
  Future<ProStatus> restore(PurchaseScope scope) async {
    restores.add(scope);
    return status = restoredStatus;
  }
}
