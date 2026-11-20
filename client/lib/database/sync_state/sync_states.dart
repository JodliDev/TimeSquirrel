import '../settings/settings_dao.dart';

/// Connection to a sync server
class SyncState {
  final String url;
  final bool enabled;
  final DateTime? lastSync;
  final int? userId;
  final String? token;

  const SyncState({
    required this.url,
    this.enabled = false,
    this.lastSync,
    this.userId,
    this.token,
  });
}

/// Stores the (single) [SyncState] in the settings table
class SyncStates {
  final SettingsDao _settings;

  SyncStates(this._settings);

  Future<SyncState?> getSyncState() async {
    final url = await _settings.loadString(SettingsKey.syncUrl);
    if (url == null) return null;
    final lastSync = await _settings.loadInt(SettingsKey.syncLastSync);
    final userId = await _settings.loadInt(SettingsKey.syncUserId);
    final token = await _settings.loadString(SettingsKey.syncToken);
    return SyncState(
      url: url,
      enabled: userId == null || token == null ? false : await _settings.loadBool(SettingsKey.syncEnabled) ?? false,
      lastSync: lastSync == null ? null : DateTime.fromMillisecondsSinceEpoch(lastSync),
      userId: userId,
      token: token,
    );
  }

  /// Returns the number of updated sync states
  Future<void> updateLastSync(DateTime lastSync) async {
    await _settings.saveInt(SettingsKey.syncLastSync, lastSync.millisecondsSinceEpoch);
  }

  /// Returns the number of updated sync states
  Future<void> clearCredentials() async {
    await _settings.deleteKey(SettingsKey.syncUserId);
    await _settings.deleteKey(SettingsKey.syncToken);
  }

  /// Saves the sync state for [url]. Values of a previously stored sync state for a different url are discarded.
  /// Null values for [lastSync], [userId] and [token] keep the stored values of the same url.
  Future<void> saveSyncState({
    required String url,
    required bool enabled,
    DateTime? lastSync,
    int? userId,
    String? token,
  }) {
    final normalizedUrl = url.trim();
    return _settings.transaction(() async {
      await _settings.saveString(SettingsKey.syncUrl, normalizedUrl);
      await _settings.saveBool(SettingsKey.syncEnabled, enabled);
      await _settings.saveInt(SettingsKey.syncLastSync, lastSync?.millisecondsSinceEpoch);
      await _settings.saveInt(SettingsKey.syncUserId, userId);
      await _settings.saveString(SettingsKey.syncToken, token);
    });
  }
}
