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

PurchaseService createSdkPurchaseService(SettingsDao settings, AccountAppUserIds accountAppUserIds, bool hasStore) =>
    SdkPurchaseService(settings, accountAppUserIds, hasStore);

class SdkPurchaseService extends PurchaseService {
  final String apiKey = revenueCatApiKey;
  final bool hasStore;

  @override
  bool get canRestore => hasStore;

  @override
  bool get showsPrices => true;

  SdkPurchaseService(super.settingsDao, super.accountAppUserIds, this.hasStore, {super.revenueCatApi});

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
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async {
    final packages = await _loadSdkPackages(option, appUserId);
    return [
      for (final package in packages)
        PurchasePackage(
          package.identifier,
          _packageType(package.packageType),
          title: package.storeProduct.title,
          price: package.storeProduct.priceString,
        ),
    ];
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

  /// Restores all purchases in the shop for all userAppIds, from the lowest to the highest tier (see
  /// [PurchaseOption]), so that purchases end up at the id of the highest tier and are not moved away from it
  /// (which would disable them for the other devices or members)
  @override
  Future<bool> restore() async {
    var found = false;
    for (final type in [AppUserIdType.device, AppUserIdType.sync, AppUserIdType.team]) {
      final appUserId = await getAppUserId(type);
      if (appUserId == null) {
        continue;
      }
      await _logIn(appUserId);
      await Purchases.restorePurchases();
      if ((await loadSubscriptions(appUserId)).isNotEmpty) {
        found = true;
      }
    }
    return found;
  }
}
