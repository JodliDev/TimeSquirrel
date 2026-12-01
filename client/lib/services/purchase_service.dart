import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:time_squirrel_client/methods.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants.dart';
import '../database/settings/settings_dao.dart';
import '../database/sync_state/sync_states.dart';
import 'sdk_purchase_backend.dart';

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
  lifetime(null, r'$rc_lifetime'),
  yearly(12, r'$rc_annual'),
  monthly(1, r'$rc_monthly');

  /// Null for [lifetime]
  final int? months;

  /// Identifier of the RevenueCat package of this period
  final String packageIdentifier;

  const PurchasePeriod(this.months, this.packageIdentifier);
}

/// A purchasable package of [period]. [price] and [priceString] are null if prices are unknown.
class PurchasePackage {
  final PurchasePeriod period;
  final double? price;
  final String? priceString;

  /// Package of the store SDK (if purchases are made via the SDK). Not typed, so that this file does not depend on
  /// purchases_flutter (see sdk_purchase_backend.dart).
  final Object? package;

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
/// The domain is part of the hashed id so that self hosted servers cannot claim the purchases of other servers.
/// Must stay in sync with getCloudAppUserId in server/src/payment.service.ts.
String? syncAppUserId(SyncState? state) {
  final userId = state?.userId;
  final userName = state?.userName;
  if (state == null || userId == null || userName == null) return null;
  return hashSecret('${syncDomain(state)}-$userId-$userName');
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

  /// Called when the user starts using purchases on this device (e.g. opens a purchase screen). Returns true if
  /// [loadStatus] has to be called again, because it skipped checks before (see [WebLinkPurchaseBackend]).
  Future<bool> allowStatusChecks() async => false;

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

/// Purchases are made via web purchase links even where purchases_flutter is supported. Set with
/// `--dart-define=PURCHASES=web` for builds that are not installed from a store (e.g. the .dmg for macOS), where the
/// store SDK cannot sell anything. Implied if the SDK is left out of the build (see sdk_purchase_backend_stub.dart).
const useWebPurchases = String.fromEnvironment('PURCHASES') == 'web' || !storeSdkIncluded;

/// The store whose API key is used on the current platform, named as the server expects it in
/// `payment/confirmCloudPayment` (see SHOP_API_KEYS of the server)
final revenueCatShop = revenueCatApiTest.isNotEmpty
    ? 'test'
    : (kIsWeb || useWebPurchases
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

/// Whether purchases are made via purchases_flutter on the current platform
final _useSdk =
    !useWebPurchases &&
    (kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS ||
    defaultTargetPlatform == TargetPlatform.macOS);

PurchaseBackend createPurchaseBackend(SettingsDao settings) {
  if (revenueCatApiKey.isEmpty) return UnavailablePurchaseBackend();
  if (_useSdk) return createSdkPurchaseBackend(revenueCatApiKey, settings, singleUser: !kIsWeb);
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

/// Purchases via RevenueCat web purchase links (Linux and Windows, where purchases_flutter is not supported, and
/// builds with [useWebPurchases]). The status is checked via the v1 API and cached (signed) so that Pro stays active
/// while offline.
///
/// The sync id is checked whenever sync is set up (on any server), so that Pro for all synced devices that was bought
/// on another device is found right away. The device id is only checked once the user started using purchases on this
/// device (see [allowStatusChecks]) or a purchase of it is known. So without sync, starting the app does not send
/// anything to RevenueCat.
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
  bool? _statusChecksAllowed;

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

  Future<bool> _loadStatusChecksAllowed() async =>
      _statusChecksAllowed ??= await settings.loadBool(SettingsKey.purchaseStatusChecksAllowed) ?? false;

  @override
  Future<bool> allowStatusChecks() async {
    if (await _loadStatusChecksAllowed()) return false;
    _statusChecksAllowed = true;
    await settings.saveBool(SettingsKey.purchaseStatusChecksAllowed, true);
    return true;
  }

  Future<bool> _isActive(PurchaseScope scope) async {
    final appUserId = this.appUserId(scope);
    if (appUserId == null) return false;
    // Last known expiration of this id. Only saved for actual purchases.
    final cached = await settings.loadSignedString(_cacheKey(scope));
    final separator = cached?.lastIndexOf('|') ?? -1;
    final cachedExpiration = cached == null || separator == -1 || cached.substring(0, separator) != appUserId
        ? null
        : cached.substring(separator + 1);
    final mayContact = cachedExpiration != null ||
        scope == PurchaseScope.sync ||
        await _loadStatusChecksAllowed();
    if (!mayContact) return false;
    String? expiration;
    try {
      expiration = await _loadExpiration(appUserId, scope.entitlement);
      await settings.saveSignedString(_cacheKey(scope), expiration == null ? null : '$appUserId|$expiration');
    } catch (_) {
      // Offline
      expiration = cachedExpiration;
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
    await allowStatusChecks();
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
  Future<bool> isDeviceActive(String appUserId) async {
    await allowStatusChecks();
    return _isActiveExpiration(await _loadExpiration(appUserId, PurchaseScope.device.entitlement));
  }
}
