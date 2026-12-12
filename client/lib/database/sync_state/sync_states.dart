import 'package:clock/clock.dart';
import 'package:time_squirrel_client/methods.dart';

import '../../constants.dart';
import '../settings/settings_dao.dart';

/// Payment state of the account on the cloud server, as reported by the server.
/// Purchases (of the account or its team) are not part of it, they are known from the cached entitlements
/// (see `PurchaseService.loadCachedEntitlements`).
class CloudPaymentState {
  /// End of the free demo period of the account, null if the account is not in its demo period (the server only
  /// reports it during the demo period)
  final DateTime? demoExpiresDate;

  /// Whether the server rejected a sync because the payment expired
  final bool paymentExpired;

  const CloudPaymentState({this.demoExpiresDate, this.paymentExpired = false});

  /// Whether the account is (or was until [demoExpiresDate]) in its free demo period
  bool get isDemo => demoExpiresDate != null;

  /// Whether syncing is (or is about to be) locked. The server only checks expired demos once a day, so a demo that
  /// ended is treated as expired already.
  bool isExpired([DateTime? now]) {
    final demoExpiresDate = this.demoExpiresDate;
    return paymentExpired || (isDemo && !demoExpiresDate!.isAfter(now ?? clock.now()));
  }

  /// Whether the account is in a demo period that did not end yet
  bool isActiveDemo([DateTime? now]) => isDemo && !isExpired(now);

  /// Whether a subscription was bought, so that nothing has to be unlocked
  bool isUnlocked([DateTime? now]) => !isDemo && !isExpired(now);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CloudPaymentState &&
          demoExpiresDate == other.demoExpiresDate &&
          paymentExpired == other.paymentExpired;

  @override
  int get hashCode => Object.hash(demoExpiresDate, paymentExpired);

  /// Started days until the demo period ends, null if the account is not in its demo period
  int? demoDaysLeft([DateTime? now]) {
    final demoExpiresDate = this.demoExpiresDate;
    if (demoExpiresDate == null) return null;
    final remaining = demoExpiresDate.difference(now ?? clock.now());
    if (remaining.isNegative) return 0;
    return (remaining.inSeconds / Duration.secondsPerDay).ceil();
  }
}

/// Connection to a sync server
class SyncState {
  /// Whether the cloud server ([cloudUrl]) is used instead of a self hosted server
  final bool cloudSync;
  final String url;
  final bool enabled;

  /// When the last sync finished (time of this device)
  final DateTime? lastSync;

  /// Cursor of the last sync response. The server only sends changes after it
  final int? syncCursor;
  final int? userId;
  final String? userToken;
  final String? token;

  /// Optional email address that was sent to the server (only used to restore the account or for security notices)
  final String? email;

  /// Payment state of the account, only set if [cloudSync] is true
  final CloudPaymentState? payment;

  const SyncState({
    required this.url,
    this.cloudSync = false,
    this.enabled = false,
    this.lastSync,
    this.syncCursor,
    this.userId,
    this.userToken,
    this.token,
    this.email,
    this.payment,
  });

  bool get hasCredentials => userId != null && token != null;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SyncState &&
          runtimeType == other.runtimeType &&
          cloudSync == other.cloudSync &&
          url == other.url &&
          enabled == other.enabled &&
          lastSync == other.lastSync &&
          syncCursor == other.syncCursor &&
          userId == other.userId &&
          userToken == other.userToken &&
          token == other.token &&
          email == other.email &&
          payment == other.payment;

  @override
  int get hashCode => Object.hash(
        cloudSync,
        url,
        enabled,
        lastSync,
        syncCursor,
        userId,
        userToken,
        token,
        email,
        payment,
      );

  /// Generates the domain of the server of [state] (or `cloud` for the cloud server)
  String generateSyncDomainString() => cloudSync ? 'cloud' : syncDomainOf(url);

  /// Generates the app user id of the sync account.
  /// The domain is part of the hashed id so that self hosted servers cannot claim the purchases of other servers.
  /// Must stay in sync with getCloudAppUserId in server/src/payment.service.ts.
  String? generateSyncAppUserId() {
    if (userId == null || userToken == null) {
      return null;
    }
    final hash = hashSecret('${generateSyncDomainString()}-$userId-$userToken');
    return '$appUserIdTypeSync-$hash';
  }
}

/// Domain of the server of [url] (its host, with the port if the url names one). Part of the app user ids of self
/// hosted servers (see [SyncState.generateSyncAppUserId]).
String syncDomainOf(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.isEmpty) {
    return url;
  }
  return uri.hasPort ? '${uri.host}:${uri.port}' : uri.host;
}

/// Stores the (single) [SyncState] in the settings table.
/// The values are grouped by when they change:
/// - the connection and account ([saveConnection], [clearCredentials], [saveEmail])
/// - local sync preferences ([setEnabled], [updateLastSync], [updateSyncCursor])
/// - the cloud payment state ([saveCloudPaymentState], [setCloudPaymentExpired])
class SyncStates {
  static const settingsKeys = [
    SettingsKey.cloudSync,
    SettingsKey.syncUrl,
    SettingsKey.syncEnabled,
    SettingsKey.syncLastSync,
    SettingsKey.syncCursor,
    SettingsKey.syncUserId,
    SettingsKey.syncUserToken,
    SettingsKey.syncToken,
    SettingsKey.syncEmail,
    SettingsKey.cloudDemoExpiresDate,
    SettingsKey.cloudSyncPaymentExpired,
  ];

  final SettingsDao _settings;

  SyncStates(this._settings);

  Future<SyncState?> getSyncState() async {
    final cloudSync = await _settings.loadBool(SettingsKey.cloudSync) ?? false;
    final url = cloudSync ? cloudUrl : await _settings.loadString(SettingsKey.syncUrl);
    if (url == null) return null;
    final lastSync = await _settings.loadInt(SettingsKey.syncLastSync);
    final userId = await _settings.loadInt(SettingsKey.syncUserId);
    final token = await _settings.loadString(SettingsKey.syncToken);
    final userToken = await _settings.loadString(SettingsKey.syncUserToken);
    // Sync can not be enabled without credentials
    final credentialsMissing = userId == null || token == null || userToken == null;
    return SyncState(
      url: url,
      cloudSync: cloudSync,
      enabled: credentialsMissing ? false : await _settings.loadBool(SettingsKey.syncEnabled) ?? false,
      lastSync: lastSync == null ? null : DateTime.fromMillisecondsSinceEpoch(lastSync),
      syncCursor: await _settings.loadInt(SettingsKey.syncCursor),
      userId: userId,
      userToken: userToken,
      token: token,
      email: await _settings.loadString(SettingsKey.syncEmail),
      payment: cloudSync ? await getCloudPaymentState() : null,
    );
  }

  /// Saves the connection to [url], or to [cloudUrl] if [cloudSync] is true (in which case [url] is ignored), together
  /// with the credentials of the account. Sync is enabled and everything that belonged to the previous account
  /// (last sync, email address and payment state) is removed.
  Future<void> saveConnection({
    String? url,
    bool cloudSync = false,
    int? userId,
    String? userToken,
    String? token,
  }) {
    assert(cloudSync || url != null, 'Either url or cloudSync is required');
    return _settings.transaction(() async {
      await _settings.saveBool(SettingsKey.cloudSync, cloudSync);
      await _settings.saveString(SettingsKey.syncUrl, cloudSync ? null : url?.trim());
      await _settings.saveInt(SettingsKey.syncUserId, userId);
      await _settings.saveString(SettingsKey.syncUserToken, userToken);
      await _settings.saveString(SettingsKey.syncToken, token);
      await _settings.saveBool(SettingsKey.syncEnabled, true);
      await _settings.deleteKey(SettingsKey.syncLastSync);
      await _settings.deleteKey(SettingsKey.syncCursor);
      await _settings.deleteKey(SettingsKey.syncEmail);
      await _clearCloudPaymentState();
    });
  }

  /// Removes the credentials and everything that belongs to the account (e.g. the email address)
  Future<void> clearCredentials() {
    return _settings.transaction(() async {
      await _settings.deleteKey(SettingsKey.syncUserId);
      await _settings.deleteKey(SettingsKey.syncUserToken);
      await _settings.deleteKey(SettingsKey.syncToken);
      await _settings.deleteKey(SettingsKey.syncEmail);
      await _clearCloudPaymentState();
    });
  }

  /// Saves the email address of the account. Empty or null values remove it.
  Future<void> saveEmail(String? email) =>
      _settings.saveString(SettingsKey.syncEmail, email == null || email.isEmpty ? null : email);

  /// Enables or disables syncing without changing the connection
  Future<void> setEnabled(bool enabled) => _settings.saveBool(SettingsKey.syncEnabled, enabled);

  Future<void> updateLastSync(DateTime lastSync) =>
      _settings.saveInt(SettingsKey.syncLastSync, lastSync.millisecondsSinceEpoch);

  Future<void> updateSyncCursor(int cursor) => _settings.saveInt(SettingsKey.syncCursor, cursor);

  Future<CloudPaymentState> getCloudPaymentState() async {
    final demoExpiresDate = await _settings.loadInt(SettingsKey.cloudDemoExpiresDate);
    return CloudPaymentState(
      demoExpiresDate: demoExpiresDate == null ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      paymentExpired: await _settings.loadBool(SettingsKey.cloudSyncPaymentExpired) ?? false,
    );
  }

  Future<void> saveCloudPaymentState(CloudPaymentState state) {
    return _settings.transaction(() async {
      await _settings.saveInt(SettingsKey.cloudDemoExpiresDate, state.demoExpiresDate?.millisecondsSinceEpoch);
      await _settings.saveBool(SettingsKey.cloudSyncPaymentExpired, state.paymentExpired);
    });
  }

  Future<void> setCloudPaymentExpired(bool expired) =>
      _settings.saveBool(SettingsKey.cloudSyncPaymentExpired, expired);

  Future<void> _clearCloudPaymentState() async {
    await _settings.deleteKey(SettingsKey.cloudDemoExpiresDate);
    await _settings.deleteKey(SettingsKey.cloudSyncPaymentExpired);
  }
}
