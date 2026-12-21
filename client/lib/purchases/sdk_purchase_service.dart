import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';

// All code that depends on purchases_flutter lives in this file. Builds without the store SDK
// remove purchases_flutter from pubspec.yaml and replace this file with
// sdk_purchase_service_stub.dart, which has to provide the same public members.

/// Whether purchases_flutter is part of this build
const storeSdkIncluded = true;

PurchaseService createSdkPurchaseService(SettingsDao settings, bool hasStore) => SdkPurchaseService(settings, hasStore);

class SdkPurchaseService extends PurchaseService {
  final String apiKey = revenueCatApiKey;
  final bool hasStore;

  @override
  bool get canRestore => hasStore;

  @override
  bool get showsPrices => true;

  SdkPurchaseService(super.settingsDao, this.hasStore, {super.revenueCatApi});

  /// Configures the SDK for [appUserId] or switches to it
  Future<void> _logIn(String appUserId) async {
    if (!await Purchases.isConfigured) {
      await Purchases.configure(PurchasesConfiguration(apiKey)..appUserID = appUserId);
    }
    else if (await Purchases.appUserID != appUserId) {
      await Purchases.logIn(appUserId);
    }
  }

  Future<List<Package>> _loadSdkPackages(PurchaseOption option, String appUserId) async {
    await _logIn(appUserId);
    final offerings = await Purchases.getOfferings();
    return offerings.getOffering(option.offering)?.availablePackages ?? [];
  }

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async =>
      (await loadAllPackages(appUserId))[option]!;

  /// Loads the offerings only once for all options
  @override
  Future<Map<PurchaseOption, List<PurchasePackage>>> loadAllPackages(String appUserId) async {
    await _logIn(appUserId);
    final offerings = await Purchases.getOfferings();
    return {
      for (final option in PurchaseOption.values)
        option: [
          for (final package in offerings.getOffering(option.offering)?.availablePackages ?? <Package>[])
            PurchasePackage(
              package.identifier,
              _packageType(package.packageType),
              title: package.storeProduct.title,
              price: package.storeProduct.priceString,
            ),
        ],
    };
  }

  PurchasePackageType _packageType(PackageType type) => switch (type) {
    PackageType.lifetime => PurchasePackageType.lifetime,
    PackageType.annual => PurchasePackageType.annual,
    PackageType.sixMonth => PurchasePackageType.sixMonth,
    PackageType.threeMonth => PurchasePackageType.threeMonth,
    PackageType.twoMonth => PurchasePackageType.twoMonth,
    PackageType.monthly => PurchasePackageType.monthly,
    PackageType.weekly => PurchasePackageType.weekly,
    PackageType.custom || PackageType.unknown => PurchasePackageType.custom,
  };

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) async {
    final packages = await _loadSdkPackages(option, appUserId);
    final sdkPackage = packages.where((p) => p.identifier == package.identifier).firstOrNull;
    if (sdkPackage == null) {
      throw StateError('Package ${package.identifier} not found in offering ${option.offering}');
    }
    try {
      await Purchases.purchase(PurchaseParams.package(sdkPackage));
      return PurchaseOutcome.finished;
    } on PlatformException catch (e) {
      switch (PurchasesErrorHelper.getErrorCode(e)) {
        case PurchasesErrorCode.purchaseCancelledError:
          return PurchaseOutcome.cancelled;
        case PurchasesErrorCode.paymentPendingError:
          return PurchaseOutcome.pending;
        default:
          rethrow;
      }
    }
  }

  /// Restores the purchases of the store account to the own app user id. RevenueCat moves them away from the app user
  /// id they were bought with (e.g. the one of another device or a previous installation).
  @override
  Future<bool> restore() async {
    await _logIn(await getOwnAppUserId());
    await Purchases.restorePurchases();
    return (await loadEntitlements(PurchaseSource.own)).isNotEmpty;
  }
}
