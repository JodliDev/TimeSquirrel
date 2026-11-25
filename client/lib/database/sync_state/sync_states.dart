import '../../constants.dart';
import '../settings/settings_dao.dart';

/// Connection to a sync server
class SyncState {
  /// Whether the cloud server ([cloudUrl]) is used instead of a self hosted server
  final bool cloudSync;
  final DateTime? cloudDemoExpiresDate;
  final bool? cloudIsDemo;
  final String url;
  final bool enabled;
  final DateTime? lastSync;
  final int? userId;
  final String? userName;
  final String? token;

  /// Optional email address that was sent to the server (only used to restore the account or for security notices)
  final String? email;

  const SyncState({
    required this.url,
    this.cloudSync = false,
    this.cloudDemoExpiresDate,
    this.cloudIsDemo,
    this.enabled = false,
    this.lastSync,
    this.userId,
    this.userName,
    this.token,
    this.email,
  });

  bool get hasCredentials => userId != null && token != null;
}

/// Stores the (single) [SyncState] in the settings table
class SyncStates {
  final SettingsDao _settings;

  SyncStates(this._settings);

  Future<SyncState?> getSyncState() async {
    final cloudSync = await _settings.loadBool(SettingsKey.cloudSync) ?? false;
    final url = cloudSync ? cloudUrl : await _settings.loadString(SettingsKey.syncUrl);
    if (url == null) return null;
    final cloudDemoExpiresDate = cloudSync
        ? DateTime.fromMillisecondsSinceEpoch(await _settings.loadInt(SettingsKey.cloudDemoExpiresDate) ?? 0)
        : null;
    final cloudIsDemo = await _settings.loadBool(SettingsKey.cloudIsDemo);
    final lastSync = await _settings.loadInt(SettingsKey.syncLastSync);
    final userId = await _settings.loadInt(SettingsKey.syncUserId);
    final token = await _settings.loadString(SettingsKey.syncToken);
    final userName = await _settings.loadString(SettingsKey.syncUserName);
    final enabled = userId == null || token == null || userName == null;
    return SyncState(
      url: url,
      cloudSync: cloudSync,
      cloudDemoExpiresDate: cloudDemoExpiresDate,
      cloudIsDemo: cloudIsDemo,
      enabled: enabled ? false : await _settings.loadBool(SettingsKey.syncEnabled) ?? false,
      lastSync: lastSync == null ? null : DateTime.fromMillisecondsSinceEpoch(lastSync),
      userId: userId,
      userName: userName,
      token: token,
      email: await _settings.loadString(SettingsKey.syncEmail),
    );
  }

  /// Returns the number of updated sync states
  Future<void> updateLastSync(DateTime lastSync) async {
    await _settings.saveInt(SettingsKey.syncLastSync, lastSync.millisecondsSinceEpoch);
  }

  /// Removes the credentials and everything that belongs to the account (e.g. the email address)
  Future<void> clearCredentials() {
    return _settings.transaction(() async {
      await _settings.deleteKey(SettingsKey.syncUserId);
      await _settings.deleteKey(SettingsKey.syncUserName);
      await _settings.deleteKey(SettingsKey.syncToken);
      await _settings.deleteKey(SettingsKey.syncEmail);
    });
  }

  /// Updates the cloud payment state
  Future<void> setCloudSyncPaymentState(bool expired) async {
    await _settings.saveBool(SettingsKey.cloudSyncPaymentExpired, expired);
  }

  /// Gets the cloud syncpayment state
  Future<bool> getCloudSyncPaymentState() async {
    return await _settings.loadBool(SettingsKey.cloudSyncPaymentExpired) ?? false;
  }

  /// Saves the email address of the account. Empty or null values remove it.
  Future<void> saveEmail(String? email) =>
      _settings.saveString(SettingsKey.syncEmail, email == null || email.isEmpty ? null : email);

  /// Saves the sync state for [url], or for [cloudUrl] if [cloudSync] is true (in which case [url] is ignored).
  /// All previously stored values are replaced, except the email address (see [saveEmail]).
  Future<void> saveSyncState({
    String? url,
    bool cloudSync = false,
    int? cloudDemoExpiresDate,
    bool? cloudIsDemo,
    required bool enabled,
    DateTime? lastSync,
    int? userId,
    String? userName,
    String? token,
  }) {
    assert(cloudSync || url != null, 'Either url or cloudSync is required');
    return _settings.transaction(() async {
      await _settings.saveBool(SettingsKey.cloudSync, cloudSync);
      await _settings.saveInt(SettingsKey.cloudDemoExpiresDate, cloudDemoExpiresDate ?? 0);
      await _settings.saveBool(SettingsKey.cloudIsDemo, cloudIsDemo);
      await _settings.saveString(SettingsKey.syncUrl, cloudSync ? null : url?.trim());
      await _settings.saveBool(SettingsKey.syncEnabled, enabled);
      await _settings.saveInt(SettingsKey.syncLastSync, lastSync?.millisecondsSinceEpoch);
      await _settings.saveInt(SettingsKey.syncUserId, userId);
      await _settings.saveString(SettingsKey.syncUserName, userName);
      await _settings.saveString(SettingsKey.syncToken, token);
    });
  }
}
