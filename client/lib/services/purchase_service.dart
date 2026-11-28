import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../database/settings/settings_dao.dart';
import '../database/sync_state/sync_states.dart';

/// What a purchase is made for
enum PurchaseScope {
  /// Lifetime Pro for this platform: only this device (or, on store platforms, every device of the same platform that
  /// shares the store account or sync)
  device(revenueCatOfferingProDevice, revenueCatEntitlementProDevice, revenueCatWebLinkProDevice, [PurchasePeriod.lifetime]),

  /// Pro for all devices that are synced with the same account
  sync(revenueCatOfferingProSync, revenueCatEntitlementProSync, revenueCatWebLinkProSync, [
    PurchasePeriod.lifetime,
    ..._subscriptionPeriods,
  ]),

  /// Using the cloud server for sync. Bought for the sync account, but validated by the cloud server.
  cloud(revenueCatOfferingCloudSync, revenueCatEntitlementCloudSync, revenueCatWebLinkCloudSync, _subscriptionPeriods);

  final String offering;
  final String entitlement;
  final String webLink;

  /// The periods that are offered for this scope, in the order they are shown
  final List<PurchasePeriod> periods;

  const PurchaseScope(this.offering, this.entitlement, this.webLink, this.periods);
}

const _subscriptionPeriods = [PurchasePeriod.yearly, PurchasePeriod.monthly];

/// Billing periods of purchases
enum PurchasePeriod {
  /// A one-time purchase that never expires
  lifetime(null, PackageType.lifetime, r'$rc_lifetime'),
  yearly(12, PackageType.annual, r'$rc_annual'),
  monthly(1, PackageType.monthly, r'$rc_monthly');

  /// Null for [lifetime]
  final int? months;
  final PackageType packageType;

  /// Identifier of the RevenueCat package that has [packageType]
  final String packageIdentifier;

  const PurchasePeriod(this.months, this.packageType, this.packageIdentifier);
}

/// A purchasable package of [period]. [price] and [priceString] are null if prices are unknown.
class PurchasePackage {
  final PurchasePeriod period;
  final double? price;
  final String? priceString;

  /// Package of the SDK (if purchases are made via the SDK)
  final Package? package;

  const PurchasePackage(this.period, {this.price, this.priceString, this.package});
}

/// Which scopes are active
typedef ProStatus = ({bool device, bool sync});

/// App user ids that are used in RevenueCat. [sync] is null if sync is not set up.
typedef PurchaseUserIds = ({String device, String? sync});

/// The user cancelled a purchase
class PurchaseCancelledException implements Exception {
  const PurchaseCancelledException();
}

/// The app user id of the sync account of [state], or null if sync is not set up.
/// The domain is part of the id so that self hosted servers cannot claim the purchases of other servers.
String? syncAppUserId(SyncState? state) {
  final userId = state?.userId;
  final userName = state?.userName;
  if (state == null || userId == null || userName == null) return null;
  return '${syncDomain(state)}-$userId-$userName';
}

/// The domain of the server of [state] (or `cloud` for the cloud server)
String syncDomain(SyncState state) {
  if (state.cloudSync) return 'cloud';
  final uri = Uri.tryParse(state.url);
  if (uri == null || uri.host.isEmpty) return state.url;
  return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
}

/// Saving in percent (rounded down) of [package] compared to paying [monthly] for the same time.
/// Returns null if prices are unknown or there is no saving.
int? savingPercent(PurchasePackage package, PurchasePackage? monthly) {
  final price = package.price;
  final monthlyPrice = monthly?.price;
  final months = package.period.months;
  if (price == null || monthlyPrice == null || months == null || monthlyPrice <= 0) return null;
  final percent = ((1 - price / (monthlyPrice * months)) * 100).floor();
  return percent > 0 ? percent : null;
}

/// Loads the app user id of this device or creates a random one on first use
Future<String> loadOrCreateDeviceAppUserId(SettingsDao settings) async {
  final existing = await settings.loadSignedString(SettingsKey.purchaseDeviceUserId);
  if (existing != null) return existing;
  final random = Random.secure();
  final id = '$platformName-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  await settings.saveSignedString(SettingsKey.purchaseDeviceUserId, id);
  return id;
}

/// Whether [appUserId] is a device app user id (see [loadOrCreateDeviceAppUserId]) that was created on this platform
bool isDeviceAppUserIdOfThisPlatform(String appUserId) =>
    RegExp('^${RegExp.escape(platformName)}-[0-9a-f]{32}\$').hasMatch(appUserId);

/// Replaces the app user id of this device, e.g. with the one of a previous installation
Future<void> saveDeviceAppUserId(SettingsDao settings, String appUserId) =>
    settings.saveSignedString(SettingsKey.purchaseDeviceUserId, appUserId);

/// Where purchases are made and validated. All checks happen in the client because the sync server is not trusted.
abstract class PurchaseBackend {
  /// Whether purchases can be restored (only possible with store purchases)
  bool get canRestore;

  /// Whether prices are known before a purchase
  bool get showsPrices;

  /// Whether this platform supports purchases at all (e.g. false if no API key was provided)
  bool get isAvailable => true;

  /// The store that purchases are made in, see [revenueCatShop]
  String get shop => revenueCatShop;

  /// Whether the user needs to know the device app user id, because the purchase of this platform can only be restored
  /// by entering it (see [isDeviceActive])
  bool get showsAppUserId => !canRestore;

  /// Has to be called before anything else and whenever the ids change
  Future<void> setUserIds(PurchaseUserIds ids);

  /// The app user id that is used for purchases of [scope]
  String? appUserId(PurchaseScope scope);

  Future<ProStatus> loadStatus();

  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope);

  /// Throws [PurchaseCancelledException] if the user cancelled. Returns the new status, or null if the purchase
  /// is finished outside of the app (in which case the status has to be reloaded once the user returns).
  Future<ProStatus?> purchase(PurchaseScope scope, PurchasePackage package);

  Future<ProStatus> restore(PurchaseScope scope);

  /// Whether [appUserId] has an active purchase of [PurchaseScope.device]. Used to verify the app user id of a
  /// previous installation before it replaces the current one. Does not change the current app user ids.
  Future<bool> isDeviceActive(String appUserId);
}

/// Name of the platform the app runs on, as shown to the user
String get platformName {
  if (kIsWeb) return 'Web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
}

/// The store whose API key is used on the current platform, named as the server expects it in
/// `payment/confirmCloudPayment` (see SHOP_API_KEYS of the server)
final revenueCatShop = revenueCatApiTest.isNotEmpty
    ? 'test'
    : (kIsWeb
        ? 'web'
        : switch (defaultTargetPlatform) {
            TargetPlatform.android => 'android',
            TargetPlatform.iOS => 'ios',
            TargetPlatform.macOS => 'macos',
            _ => 'web', // Only used for the v1 API, purchases are made via the web purchase links
          });

/// The API key of [revenueCatShop]. Empty if purchases are not configured.
final revenueCatApiKey = switch (revenueCatShop) {
  'test' => revenueCatApiTest,
  'android' => revenueCatApiAndroid,
  'ios' => revenueCatApiIos,
  'macos' => revenueCatApiMacOS,
  _ => revenueCatApiWeb,
};

/// Whether purchases_flutter supports the current platform
final _sdkSupported =
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS;

PurchaseBackend createPurchaseBackend(SettingsDao settings) {
  if (revenueCatApiKey.isEmpty) return UnavailablePurchaseBackend();
  if (_sdkSupported) return SdkPurchaseBackend(revenueCatApiKey, settings, singleUser: !kIsWeb);
  return WebLinkPurchaseBackend(revenueCatApiKey, settings);
}

/// Used when purchases are not configured
class UnavailablePurchaseBackend extends PurchaseBackend {
  @override
  bool get canRestore => false;

  @override
  bool get showsPrices => false;

  @override
  bool get isAvailable => false;

  @override
  Future<void> setUserIds(PurchaseUserIds ids) async {}

  @override
  String? appUserId(PurchaseScope scope) => null;

  @override
  Future<ProStatus> loadStatus() async => (device: false, sync: false);

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope) async => const [];

  @override
  Future<ProStatus?> purchase(PurchaseScope scope, PurchasePackage package) => throw UnsupportedError('Purchases are not configured');

  @override
  Future<ProStatus> restore(PurchaseScope scope) => throw UnsupportedError('Purchases are not configured');

  @override
  Future<bool> isDeviceActive(String appUserId) async => false;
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
          await Purchases.purchase(PurchaseParams.package(package.package!));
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

/// Purchases via RevenueCat web purchase links (Linux and Windows, where purchases_flutter is not supported).
/// The status is checked via the v1 API and cached (signed) so that Pro stays active while offline.
class WebLinkPurchaseBackend extends PurchaseBackend {
  static const _apiUrl = 'https://api.revenuecat.com/v1/subscribers/';
  static const _webLinkUrl = 'https://pay.rev.cat/';
  static const _lifetime = 'lifetime';

  final String apiKey;
  final SettingsDao settings;
  final http.Client client;
  final Future<bool> Function(Uri url) openUrl;

  /// Web purchase link (or its token) of each scope
  final String Function(PurchaseScope scope) webLink;
  PurchaseUserIds? _ids;

  WebLinkPurchaseBackend(
    this.apiKey,
    this.settings, {
    http.Client? client,
    this.openUrl = _launch,
    this.webLink = _defaultWebLink,
  }) : client = client ?? http.Client();

  static Future<bool> _launch(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

  static String _defaultWebLink(PurchaseScope scope) => scope.webLink;

  @override
  bool get canRestore => false;

  @override
  bool get showsPrices => false;

  @override
  Future<void> setUserIds(PurchaseUserIds ids) async => _ids = ids;

  @override
  String? appUserId(PurchaseScope scope) => scope == PurchaseScope.device ? _ids?.device : _ids?.sync;

  static SettingsKey _cacheKey(PurchaseScope scope) =>
      scope == PurchaseScope.device ? SettingsKey.purchaseDeviceCache : SettingsKey.purchaseSyncCache;

  @override
  Future<ProStatus> loadStatus() async {
    final (device, sync) = await (_isActive(PurchaseScope.device), _isActive(PurchaseScope.sync)).wait;
    return (device: device, sync: sync);
  }

  Future<bool> _isActive(PurchaseScope scope) async {
    final appUserId = this.appUserId(scope);
    if (appUserId == null) return false;
    String? expiration;
    try {
      expiration = await _loadExpiration(appUserId, scope.entitlement);
      await settings.saveSignedString(_cacheKey(scope), expiration == null ? null : '$appUserId|$expiration');
    } catch (_) {
      // Offline: Use the last known expiration of this id
      final cached = await settings.loadSignedString(_cacheKey(scope));
      final separator = cached?.lastIndexOf('|') ?? -1;
      if (cached == null || separator == -1 || cached.substring(0, separator) != appUserId) return false;
      expiration = cached.substring(separator + 1);
    }
    return _isActiveExpiration(expiration);
  }

  static bool _isActiveExpiration(String? expiration) {
    if (expiration == null) return false;
    if (expiration == _lifetime) return true;
    final date = DateTime.tryParse(expiration);
    return date != null && date.isAfter(DateTime.now());
  }

  /// Latest expiration date of [entitlement] (or [_lifetime]), null if it was never purchased
  Future<String?> _loadExpiration(String appUserId, String entitlement) async {
    final response = await client.get(
      Uri.parse('$_apiUrl${Uri.encodeComponent(appUserId)}'),
      headers: {'Authorization': 'Bearer $apiKey', 'Content-Type': 'application/json'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('RevenueCat responded with status ${response.statusCode}');
    }
    final entitlements = (jsonDecode(response.body) as Map)['subscriber']?['entitlements'] as Map?;
    final info = entitlements?[entitlement] as Map?;
    if (info == null) return null;
    final expires = info['expires_date'] as String?;
    if (expires == null) return _lifetime;
    final gracePeriodExpires = info['grace_period_expires_date'] as String?;
    // Both are ISO 8601 dates in UTC, so they can be compared as strings
    return gracePeriodExpires != null && gracePeriodExpires.compareTo(expires) > 0 ? gracePeriodExpires : expires;
  }

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseScope scope) async =>
      appUserId(scope) == null || webLink(scope).isEmpty ? const [] : [for (final period in scope.periods) PurchasePackage(period)];

  @override
  Future<ProStatus?> purchase(PurchaseScope scope, PurchasePackage package) async {
    final configured = webLink(scope);
    final link = configured.startsWith('http') ? configured : '$_webLinkUrl$configured';
    final url = Uri.parse(
      '${link.replaceFirst(RegExp(r'/+$'), '')}/${Uri.encodeComponent(appUserId(scope)!)}'
      '?package_id=${Uri.encodeQueryComponent(package.period.packageIdentifier)}',
    );
    if (!await openUrl(url)) throw Exception('Could not open $url');
    return null;
  }

  @override
  Future<ProStatus> restore(PurchaseScope scope) => throw UnsupportedError('Web purchases cannot be restored');

  @override
  Future<bool> isDeviceActive(String appUserId) async =>
      _isActiveExpiration(await _loadExpiration(appUserId, PurchaseScope.device.entitlement));
}
