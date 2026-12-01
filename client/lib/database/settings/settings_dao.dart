import 'dart:convert';

import 'package:crypto/crypto.dart';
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
  cloudIsDemo('cloudIsDemo'),
  cloudSyncPaymentExpired('cloudSyncPaymentExpired'),
  syncEnabled('syncEnabled'),
  syncLastSync('syncLastSync'),
  syncUserId('syncUserId'),
  syncUserName('syncUserName'),
  syncToken('syncToken'),
  syncEmail('syncEmail'),
  existsSince('existsSince'),

  /// Random app user id of this device in RevenueCat
  purchaseDeviceUserId('purchaseDeviceUserId'),

  /// App user id (device or sync) that the store purchases of this device were last moved to
  purchaseOwnerUserId('purchaseOwnerUserId'),

  /// Whether the user confirmed to have saved the device app user id, on platforms where purchases cannot be restored
  /// by the store. The id only changes on creation (not confirmed yet) and when it is restored (entered by the user).
  purchaseDeviceUserIdConfirmed('purchaseDeviceUserIdConfirmed'),

  /// Last known expiration of the device / sync subscription (signed), for platforms without SDK
  purchaseDeviceCache('purchaseDeviceCache'),
  purchaseSyncCache('purchaseSyncCache'),

  /// Whether the user started using purchases on this device (opened a purchase screen, bought or restored).
  /// Until then, platforms without SDK do not contact RevenueCat, see `WebLinkPurchaseBackend`.
  purchaseStatusChecksAllowed('purchaseStatusChecksAllowed');

  final String value;

  const SettingsKey(this.value);
}

/// Stores settings as key-value pairs. Values are stored as strings and parsed by the typed variants.
/// The default values can be nullable (e.g. `loadInt<int?>(key, null)`) to detect missing settings.
@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<AppDatabase> with _$SettingsDaoMixin {
  static const _signatureSeparator = '.';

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

  Future<void> saveSignedString(SettingsKey key, String? value) =>
      saveString(key, value == null ? null : '$value$_signatureSeparator${_sign(key, value)}');

  Future<void> saveSignedInt(SettingsKey key, int? value) => saveSignedString(key, value?.toString());

  Future<String?> loadSignedString(SettingsKey key) async {
    final stored = await _load(key);
    if (stored == null) return null;
    final separatorIndex = stored.lastIndexOf(_signatureSeparator);
    if (separatorIndex == -1) return null;
    final value = stored.substring(0, separatorIndex);
    final signature = stored.substring(separatorIndex + 1);
    return signature == _sign(key, value) ? value : null;
  }

  Future<int?> loadSignedInt(SettingsKey key) async {
    final value = await loadSignedString(key);
    return (value == null ? null : int.tryParse(value));
  }

  /// The key is part of the signed message so that a signed value can not be copied to another key.
  String _sign(SettingsKey key, String value) =>
      Hmac(sha256, utf8.encode(hmacKey)).convert(utf8.encode('${key.value}:$value')).toString();

  Future<void> deleteKey(SettingsKey key) {
    return (delete(settings)..where((tbl) => tbl.key.equals(key.value))).go();
  }
}
