import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:drift/drift.dart';
import 'package:time_squirrel_client/constants.dart';

import '../database.dart';
import '../tables.dart';

part 'settings_dao.g.dart';

/// Keys of the rows in the [Settings] table
enum SettingsKey {
  syncUrl('syncUrl'),
  cloudSync('cloudSync'),
  cloudDemoExpiresDate('cloudDemoExpiresDate'),
  cloudSyncPaymentExpired('cloudSyncPaymentExpired'),
  syncEnabled('syncEnabled'),
  syncLastSync('syncLastSync'),
  syncCursor('syncCursor'),
  syncUserId('syncUserId'),
  syncToken('syncToken'),
  syncEmail('syncEmail'),
  // The name of this device if the user changed it (see AccountService.loadDeviceName)
  syncDeviceName('syncDeviceName'),
  // Tasks that were assigned to the user while the app was not running (see SyncService.assignedTasksStream)
  unseenAssignedTasks('unseenAssignedTasks'),
  userLabel('userLabel'),
  teamId('teamId'),
  teamPermissions('teamPermissions'),
  teamJoinRequest('teamJoinRequest'),
  // TeamInfo of the last team/getInfo request (see TeamStates)
  teamInfo('teamInfo'),
  existsSince('existsSince'),
  // Whether the user was told that the trial of Pro ended (see trialEndedDialogProvider)
  trialEndedDialogShown('trialEndedDialogShown'),
  // Whether the welcome dialog was shown (see welcomeDialogProvider)
  welcomeShown('welcomeShown'),
  purchaseInfo('purchaseInfo'),
  purchasePending('purchasePending'),
  // Session.purchaseIdVersion of the server when the borrowed app user ids were loaded (see SyncService)
  purchaseIdVersion('purchaseIdVersion'),
  closeToTray('closeToTray'),
  showRecordingFloatingNotification('showRecordingFloatingNotification'),
  currency('currency'),
  timesheetRounding('timesheetRounding'),
  firstDayOfWeek('firstDayOfWeek'),
  // The tab of the home screen that was selected last (see HomeScreen)
  homeTab('homeTab'),
  // The project that was selected last in the recording controls (see RecordingControls)
  lastRecordingProject('lastRecordingProject');

  final String value;

  const SettingsKey(this.value);
}

/// Stores settings as key-value pairs. Values are stored as strings and parsed by the typed variants.
/// The default values can be nullable (e.g. `loadInt<int?>(key, null)`) to detect missing settings.
@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<AppDatabase> with _$SettingsDaoMixin {
  /// Synchronous, so that it does not depend on the zone it was first used in (e.g. in tests)
  static final _cipher = DartAesGcm.with256bits();

  /// Derived from [settingsKey], which can have any length
  static final _secretKey = SecretKeyData(sha256.convert(utf8.encode(settingsKey)).bytes);

  SettingsDao(super.attachedDatabase);

  Future<String?> _load(SettingsKey key) async {
    final row = await (select(settings)..where((tbl) => tbl.key.equals(key.value))).getSingleOrNull();
    return row?.value;
  }

  Future<void> saveString(SettingsKey key, String? value) async {
    if (value == null) {
      await deleteKey(key);
    }
    else {
      await into(settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key.value, value: value));
    }
  }

  Future<void> saveInt(SettingsKey key, int? value) => saveString(key, value?.toString());

  Future<void> saveBool(SettingsKey key, bool? value) => saveString(key, value?.toString());

  Future<String?> loadString(SettingsKey key) async {
    return _load(key);
  }

  Future<int?> loadInt(SettingsKey key) async {
    final value = await _load(key);
    return (value == null ? null : int.tryParse(value));
  }

  Future<bool?> loadBool(SettingsKey key) async {
    final value = await _load(key);
    return (value == null ? null : bool.tryParse(value));
  }

  /// Saves [value] encrypted, so that it can neither be read nor changed outside of the app
  Future<void> saveEncryptedString(SettingsKey key, String? value) async {
    if (value == null) {
      return deleteKey(key);
    }
    final box = _cipher.encryptSync(utf8.encode(value), secretKeyData: _secretKey, aad: _aad(key));
    await saveString(key, base64.encode(box.concatenation()));
  }

  Future<void> saveEncryptedInt(SettingsKey key, int? value) => saveEncryptedString(key, value?.toString());

  /// Null if the value is missing or was changed outside of the app (see [saveEncryptedString])
  Future<String?> loadEncryptedString(SettingsKey key) async {
    final stored = await _load(key);
    if (stored == null) return null;
    try {
      final box = SecretBox.fromConcatenation(
        base64.decode(stored),
        nonceLength: _cipher.nonceLength,
        macLength: _cipher.macAlgorithm.macLength,
      );
      return utf8.decode(_cipher.decryptSync(box, secretKeyData: _secretKey, aad: _aad(key)));
    } catch (_) {
      return null;
    }
  }

  Future<int?> loadEncryptedInt(SettingsKey key) async {
    final value = await loadEncryptedString(key);
    return (value == null ? null : int.tryParse(value));
  }

  /// The key is authenticated with the value so that an encrypted value can not be copied to another key
  static List<int> _aad(SettingsKey key) => utf8.encode(key.value);

  Future<void> deleteKey(SettingsKey key) {
    return (delete(settings)..where((tbl) => tbl.key.equals(key.value))).go();
  }
}
