import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../constants.dart';
import '../database/settings/settings_dao.dart';
import 'purchase_service.dart';

// All code that depends on purchases_flutter lives in this file. Builds without the store SDK
// remove purchases_flutter from pubspec.yaml and replace this file with
// sdk_purchase_backend_stub.dart, which has to provide the same public members.

/// Whether purchases_flutter is part of this build
const storeSdkIncluded = true;

PurchaseBackend createSdkPurchaseBackend(String apiKey, SettingsDao settings, {required bool singleUser}) =>
    SdkPurchaseBackend(apiKey, settings, singleUser: singleUser);

extension on PurchasePeriod {
  PackageType get packageType => switch (this) {
        PurchasePeriod.lifetime => PackageType.lifetime,
        PurchasePeriod.yearly => PackageType.annual,
        PurchasePeriod.monthly => PackageType.monthly,
      };
}

/// Purchases via purchases_flutter (Android, iOS, macOS and web)
///
/// On store platforms ([singleUser]), a store account can only belong to one app user id. So only one id is used:
/// The sync id if sync is set up, the device id otherwise. Device subscriptions that are found under the sync id
/// are only valid on platforms of the store they were bought in. When the id changes (sync was set up or
/// disconnected), the purchases of the store account are moved to the new id.
/// On web, purchases are not bound to a store account, so each scope uses its own id.
class SdkPurchaseBackend extends PurchaseBackend {
  final String apiKey;
  final SettingsDao settings;
  final bool singleUser;
  PurchaseUserIds? _ids;
  bool _configured = false;

  /// Serializes calls since the SDK only knows one app user id at a time
  Future<void> _lock = Future.value();

  SdkPurchaseBackend(this.apiKey, this.settings, {required this.singleUser});

  @override
  bool get canRestore => singleUser;

  @override
  bool get showsPrices => true;

  @override
  String? appUserId(PurchaseScope scope) {
    final ids = _ids;
    if (ids == null) return null;
    if (singleUser) return ids.sync ?? ids.device;
    return scope == PurchaseScope.device ? ids.device : ids.sync;
  }

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final result = _lock.then((_) => action());
    _lock = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> setUserIds(PurchaseUserIds ids) => _synchronized(() async {
    _ids = ids;
    final appUserId = this.appUserId(PurchaseScope.device)!;
    if (!_configured) {
      await Purchases.configure(PurchasesConfiguration(apiKey)..appUserID = appUserId);
      _configured = true;
    } else {
      await _logIn(appUserId);
    }
    if (singleUser) await _movePurchasesTo(appUserId);
  });

  /// Moves the purchases of this store account to [appUserId] when sync was set up or disconnected.
  /// Note that after disconnecting, all purchases of this store account (including sync subscriptions) are moved to
  /// the device id, so other synced devices lose a sync subscription that was bought with this store account.
  Future<void> _movePurchasesTo(String appUserId) async {
    final owner = await settings.loadString(SettingsKey.purchaseOwnerUserId);
    if (owner == appUserId) return;
    // On first start there is nothing to move. Restoring would take purchases away from other installations instead.
    if (owner == null && appUserId == _ids?.device) {
      await settings.saveString(SettingsKey.purchaseOwnerUserId, appUserId);
      return;
    }
    try {
      await Purchases.syncPurchasesForResult();
      await settings.saveString(SettingsKey.purchaseOwnerUserId, appUserId);
    } catch (_) {
      // Probably offline. Will be tried again on next start
    }
  }

  Future<CustomerInfo> _logIn(String appUserId) async {
    if (await Purchases.appUserID == appUserId) return Purchases.getCustomerInfo();
    return (await Purchases.logIn(appUserId)).customerInfo;
  }

  /// Customer info of the app user id of [scope], or null if [scope] has no id
  Future<CustomerInfo?> _customerInfo(PurchaseScope scope) async {
    final appUserId = this.appUserId(scope);
    return appUserId == null ? null : _logIn(appUserId);
  }

  bool _isActive(PurchaseScope scope, CustomerInfo? info) {
    final entitlement = info?.entitlements.active[scope.entitlement];
    if (entitlement == null) return false;
    if (scope == PurchaseScope.sync) return _ids?.sync != null;
    // Device subscriptions under the sync id were bought on another device with the same sync
    return appUserId(scope) == _ids?.device || _isStoreOfThisPlatform(entitlement.store);
  }

  bool _isStoreOfThisPlatform(Store store) {
    if (store == Store.testStore) return revenueCatApiTest.isNotEmpty;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => store == Store.playStore,
      TargetPlatform.iOS || TargetPlatform.macOS => store == Store.appStore || store == Store.macAppStore,
      _ => false,
    };
  }

  Future<ProStatus> _loadStatus() async {
    final deviceInfo = await _customerInfo(PurchaseScope.device);
    final syncInfo = singleUser ? deviceInfo : await _customerInfo(PurchaseScope.sync);
    return (device: _isActive(PurchaseScope.device, deviceInfo), sync: _isActive(PurchaseScope.sync, syncInfo));
  }

  @override
  Future<ProStatus> loadStatus() => _synchronized(_loadStatus);

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope) => _synchronized(() async {
        final appUserId = this.appUserId(scope);
        if (appUserId == null) return const [];
        await _logIn(appUserId);
        final offering = (await Purchases.getOfferings()).getOffering(scope.offering);
        if (offering == null) return const [];
        return [
          for (final period in scope.periods)
            for (final package in offering.availablePackages.where((p) => p.packageType == period.packageType).take(1))
              PurchasePackage(
                period,
                price: package.storeProduct.price,
                priceString: package.storeProduct.priceString,
                package: package,
              ),
        ];
      });

  @override
  Future<ProStatus?> purchase(PurchaseScope scope, PurchasePackage package) => _synchronized(() async {
        await _logIn(appUserId(scope)!);
        try {
          await Purchases.purchase(PurchaseParams.package(package.package! as Package));
        } on PlatformException catch (e) {
          if (PurchasesErrorHelper.getErrorCode(e) == PurchasesErrorCode.purchaseCancelledError) {
            throw const PurchaseCancelledException();
          }
          rethrow;
        }
        return _loadStatus();
      });

  @override
  Future<ProStatus> restore(PurchaseScope scope) => _synchronized(() async {
        await _logIn(appUserId(scope)!);
        await Purchases.restorePurchases();
        return _loadStatus();
      });

  @override
  Future<bool> isDeviceActive(String appUserId) => _synchronized(() async {
        if (singleUser) throw UnsupportedError('Store purchases are restored via the store');
        try {
          return (await _logIn(appUserId)).entitlements.active.containsKey(PurchaseScope.device.entitlement);
        } finally {
          final current = this.appUserId(PurchaseScope.device);
          if (current != null) await _logIn(current);
        }
      });
}
