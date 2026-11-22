import '../../constants.dart';
import '../settings/settings_dao.dart';

/// Connection to a sync server
class SyncState {
  /// Whether the cloud server ([cloudUrl]) is used instead of a self hosted server
  final bool cloudSync;
  final String url;
  final bool enabled;
  final DateTime? lastSync;
  final int? userId;
  final String? token;

  const SyncState({
    required this.url,
    this.cloudSync = false,
    this.enabled = false,
    this.lastSync,
    this.userId,
    this.token,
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
    final lastSync = await _settings.loadInt(SettingsKey.syncLastSync);
    final userId = await _settings.loadInt(SettingsKey.syncUserId);
    final token = await _settings.loadString(SettingsKey.syncToken);
    return SyncState(
      url: url,
      cloudSync: cloudSync,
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

  /// Saves the sync state for [url], or for [cloudUrl] if [cloudSync] is true (in which case [url] is ignored).
  /// All previously stored values are replaced.
  Future<void> saveSyncState({
    String? url,
    bool cloudSync = false,
    required bool enabled,
    DateTime? lastSync,
    int? userId,
    String? token,
  }) {
    assert(cloudSync || url != null, 'Either url or cloudSync is required');
    return _settings.transaction(() async {
      await _settings.saveBool(SettingsKey.cloudSync, cloudSync);
      await _settings.saveString(SettingsKey.syncUrl, cloudSync ? null : url?.trim());
      await _settings.saveBool(SettingsKey.syncEnabled, enabled);
      await _settings.saveInt(SettingsKey.syncLastSync, lastSync?.millisecondsSinceEpoch);
      await _settings.saveInt(SettingsKey.syncUserId, userId);
      await _settings.saveString(SettingsKey.syncToken, token);
    });
  }
}
