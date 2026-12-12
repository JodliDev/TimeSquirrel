import 'package:clock/clock.dart';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/purchases/purchase_info.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/purchases/revenue_cat_api.dart';
import 'package:time_squirrel_client/purchases/sdk_purchase_service.dart';
import 'package:url_launcher/url_launcher.dart';

PurchaseService createPurchaseService(SettingsDao settingsDao, AccountAppUserIds accountAppUserIds) {
  if (revenueCatApiKey.isEmpty) {
    return UnavailablePurchaseService(settingsDao, accountAppUserIds);
  }
  if (usePurchaseSdk) {
    return createSdkPurchaseService(settingsDao, accountAppUserIds, !kIsWeb);
  }
  return WebLinkPurchaseService(settingsDao, accountAppUserIds);
}

abstract class PurchaseService {
  final SettingsDao settingsDao;
  final RevenueCatApi revenueCatApi;
  final AccountAppUserIds _accountAppUserIds;

  /// Makes sure that concurrent calls of [getAppUserId] do not create different device app user ids
  Future<String>? _deviceAppUserIdCreation;

  bool get canRestore => false;
  bool get showsPrices => false;
  bool get purchasesSupported => true;
  String get shop => revenueCatShop;

  PurchaseService(this.settingsDao, this._accountAppUserIds, {RevenueCatApi? revenueCatApi})
      : revenueCatApi = revenueCatApi ?? RevenueCatApi(revenueCatApiKey);

  Future<bool> checkProState() async {
    final purchaseInfo = await loadPurchaseInfo();

    // Make sure changes of the sync account or its team do not invalidate the purchaseInfo.
    // This will have the app think that the purchase is valid for the new account until loadSubscriptions() is called.
    var changed = false;
    for (final type in AppUserIdType.values.where((type) => type.isAccountBound)) {
      final appUserId = _accountAppUserIds.of(type);
      if (appUserId == purchaseInfo.appUserIds[type]) {
        continue;
      }
      changed = true;
      purchaseInfo.appUserIds[type] = appUserId;
      if (appUserId == null) {
        purchaseInfo.proExpiry[type] = null;
        // We are not updating lifetime state to make sure lifetime entitlements that where seen once, stick forever.
        // Why? When a user has two devices that are connected to the same store and has bought device lifetime
        // using restore would always lock the other device out because it would move the entitlement to the new app id
        // (which is different on each device since it is random)
      }
    }
    if (changed) {
      await settingsDao.saveSignedString(SettingsKey.purchaseInfo, purchaseInfo.toJsonString());
    }

    if (purchaseInfo.isValid() && (purchaseInfo.hasLifetime() || purchaseInfo.hasSubscription())) {
      return true;
    }

    for (final entry in purchaseInfo.appUserIds.entries) {
      final appUserId = entry.value;
      if (appUserId == null || purchaseInfo.proExpiry[entry.key] == null) {
        continue;
      }
      try {
        if ((await loadSubscriptions(appUserId)).isNotEmpty) {
          return true;
        }
      } catch (_) {
        // Offline
      }
    }
    return false;
  }

  @protected
  Future<PurchaseInfo> loadPurchaseInfo() async {
    final purchaseInfoString = await settingsDao.loadSignedString(SettingsKey.purchaseInfo) ?? '{}';
    return PurchaseInfo.fromJson(purchaseInfoString, _accountAppUserIds);
  }

  /// Saves [appUserId] as the app user id of [type] together with all of its [entitlements] (active or expired)
  Future<void> _savePurchaseInfo(AppUserIdType type, String appUserId, List<Entitlement> entitlements) async {
    final lifetime = entitlements.any((entitlement) => entitlement.isLifetime);
    final expiries = entitlements.map((entitlement) => entitlement.expiry).nonNulls;
    final expiry = expiries.isEmpty ? null : expiries.reduce((a, b) => a.isAfter(b) ? a : b);

    final purchaseInfo = await loadPurchaseInfo();
    purchaseInfo.appUserIds[type] = appUserId;
    purchaseInfo.proExpiry[type] = expiry?.millisecondsSinceEpoch;
    purchaseInfo.lifetimePro[type] = lifetime;
    purchaseInfo.entitlements[type] = {
      for (final entitlement in entitlements) entitlement.identifier: entitlement.expiry?.millisecondsSinceEpoch,
    };
    await settingsDao.saveSignedString(SettingsKey.purchaseInfo, purchaseInfo.toJsonString());
  }

  /// The active entitlements of all app user ids, as cached by [loadSubscriptions]. Includes entitlements of other
  /// app user id types (e.g. a cloud sync subscription of the sync account when checking the device purchase).
  Future<List<Entitlement>> loadCachedEntitlements() async => (await loadPurchaseInfo()).activeEntitlements();

  /// Loads the entitlements of [appUserId] from RevenueCat and returns the active ones.
  /// If any entitlement (active or expired) was found, [appUserId] is saved as the app user id of its type and its
  /// entitlements are cached (see [loadCachedEntitlements]).
  /// Throws if the entitlements could not be loaded (e.g. offline).
  Future<List<Entitlement>> loadSubscriptions(String appUserId) async {
    final type = PurchaseInfo.getAppUserIdType(appUserId);
    if (type == null) {
      return [];
    }
    final allowed = allowedEntitlements[type] ?? [];

    final entitlements = await revenueCatApi.loadSubscriptions(appUserId, allowed);
    if (entitlements.isNotEmpty) {
      await _savePurchaseInfo(type, appUserId, entitlements);
    }
    return entitlements.where((entitlement) => entitlement.isActive).toList();
  }

  bool isValidAppUserId(AppUserIdType type, String appUserId) =>
      PurchaseInfo.isValidUserAppId(type, appUserId, _accountAppUserIds);

  /// The app user id of [type]. A device app user id is created if none exists.
  /// Returns null for [AppUserIdType.sync] if sync is not set up and for [AppUserIdType.team] if the sync account is
  /// not part of a team.
  Future<String?> getAppUserId(AppUserIdType type) async {
    switch (type) {
      case AppUserIdType.sync:
      case AppUserIdType.team:
        return _accountAppUserIds.of(type);
      case AppUserIdType.device:
        final info = await loadPurchaseInfo();
        final loadedAppUserId = info.appUserIds[type];
        if (loadedAppUserId != null) {
          return loadedAppUserId;
        }
        return _deviceAppUserIdCreation ??= _createDeviceAppUserId();
    }
  }

  Future<String> _createDeviceAppUserId() async {
    final appUserId = _generateDeviceAppUserId();
    await _savePurchaseInfo(AppUserIdType.device, appUserId, []);
    return appUserId;
  }

  String _generateDeviceAppUserId() {
    final random = Random.secure();
    return '$platformName-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  }

  Future<void> _savePending(PendingPurchase pending) async {
    await settingsDao.saveString(
      SettingsKey.purchasePending,
      jsonEncode({
        'appUserId': pending.appUserId,
        'option': pending.option.name,
        'started': pending.started.millisecondsSinceEpoch,
      }),
    );
  }

  Future<void> _deletePending() async {
    await settingsDao.saveString(SettingsKey.purchasePending, null);
  }

  Future<PendingPurchase?> _loadPending() async {
    final saved = await settingsDao.loadString(SettingsKey.purchasePending);
    if (saved == null) {
      return null;
    }
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return PendingPurchase(
        json['appUserId'] as String,
        PurchaseOption.values.byName(json['option'] as String),
        DateTime.fromMillisecondsSinceEpoch(json['started'] as int),
      );
    } catch (_) {
      // Unreadable, e.g. saved by an older version
      await _deletePending();
      return null;
    }
  }

  /// Checks whether a pending purchase (see [PurchaseOutcome.pending]) was finished in the meantime.
  /// The pending purchase is discarded once it is finished or after [pendingPurchaseTimeout].
  /// If [option] is given, only a pending purchase of [option] is checked.
  Future<ResumeResult> resumePurchase([PurchaseOption? option]) async {
    final pending = await _loadPending();
    if (pending == null || (option != null && pending.option != option)) {
      return const ResumeResult(ResumeState.none);
    }
    try {
      final entitlements = await loadSubscriptions(pending.appUserId);
      if (entitlements.any((entitlement) => entitlement.identifier == pending.option.entitlement)) {
        await _deletePending();
        return ResumeResult(ResumeState.finished, pending);
      }
    } catch (_) {
      // Offline
      return ResumeResult(ResumeState.failed, pending);
    }
    if (clock.now().difference(pending.started) > pendingPurchaseTimeout) {
      await _deletePending();
      return ResumeResult(ResumeState.expired, pending);
    }
    return ResumeResult(ResumeState.pending, pending);
  }

  /// Purchases [package] of [option] for the app user id of [option].
  /// Throws if there is no app user id for [option] (sync is not set up) or the purchase failed.
  Future<PurchaseOutcome> purchase(PurchaseOption option, PurchasePackage package) async {
    final appUserId = await getAppUserId(option.appUserIdType);
    if (appUserId == null) {
      throw StateError('No app user id for ${option.name}');
    }
    await _savePending(PendingPurchase(appUserId, option, clock.now()));

    final PurchaseOutcome outcome;
    try {
      outcome = await doPurchase(option, package, appUserId);
    } catch (_) {
      await _deletePending();
      rethrow;
    }

    switch (outcome) {
      case PurchaseOutcome.finished:
        await _deletePending();
        await finishPurchase(appUserId);
      case PurchaseOutcome.cancelled:
        await _deletePending();
      case PurchaseOutcome.pending:
        // Checked by resumePurchase()
        break;
    }
    return outcome;
  }

  Future<void> finishPurchase(String appUserId) async {
    await loadSubscriptions(appUserId);
  }

  /// The packages of the offering of [option] that can be bought for [appUserId]
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId);

  @protected
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId);

  /// Returns true if subscriptions were found and restored
  Future<bool> restore();
}


class UnavailablePurchaseService extends PurchaseService {
  UnavailablePurchaseService(super.settingsDao, super.accountAppUserIds, {super.revenueCatApi});

  @override
  bool get purchasesSupported => false;

  @override
  Future<void> finishPurchase(String appUserId) => throw UnsupportedError('Purchases are not configured');

  @override
  Future<bool> checkProState() async => false;

  @override
  Future<List<Entitlement>> loadSubscriptions(String appUserId) =>
      throw UnsupportedError('Purchases are not configured');

  @override
  Future<ResumeResult> resumePurchase([PurchaseOption? option]) async => const ResumeResult(ResumeState.none);

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async => [];

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) =>
      throw UnsupportedError('Purchases are not configured');

  @override
  Future<bool> restore() => throw UnsupportedError('Purchases are not configured');
}

/// Purchases are made via RevenueCat web purchase links in the browser. The package is selected on the purchase page,
/// so the whole offering is provided as a single [PurchasePackageType.webLink] package.
class WebLinkPurchaseService extends PurchaseService {
  /// Opens the web purchase link. Returns false if it could not be opened.
  final Future<bool> Function(Uri url) _openUrl;

  WebLinkPurchaseService(super.settingsDao, super.accountAppUserIds, {super.revenueCatApi, Future<bool> Function(Uri url)? openUrl})
      : _openUrl = openUrl ?? ((url) => launchUrl(url, mode: LaunchMode.externalApplication));

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async =>
      option.webLink.isEmpty ? [] : [PurchasePackage(option.offering, PurchasePackageType.webLink)];

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) async {
    final link = option.webLink.endsWith('/') ? option.webLink : '${option.webLink}/';
    final url = Uri.parse('$link${Uri.encodeComponent(appUserId)}');
    if (!await _openUrl(url)) {
      throw StateError('Could not open $url');
    }
    return PurchaseOutcome.pending;
  }

  @override
  Future<bool> restore() => throw UnsupportedError('Web purchases cannot be restored');
}
