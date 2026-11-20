import 'package:drift/drift.dart';

import '../database.dart';
import '../tables.dart';

part 'settings_dao.g.dart';

/// Keys of the rows in the [Settings] table
enum SettingsKey {
  syncUrl('syncUrl'),
  syncEnabled('syncEnabled'),
  syncLastSync('syncLastSync'),
  syncUserId('syncUserId'),
  syncToken('syncToken');

  final String value;

  const SettingsKey(this.value);
}

/// Stores settings as key-value pairs. Values are stored as strings and parsed by the typed variants.
/// The default values can be nullable (e.g. `loadInt<int?>(key, null)`) to detect missing settings.
@DriftAccessor(tables: [Settings])
class SettingsDao extends DatabaseAccessor<AppDatabase> with _$SettingsDaoMixin {
  SettingsDao(super.attachedDatabase);

  Future<String?> _load(SettingsKey key) async {
    final row = await (select(settings)..where((tbl) => tbl.key.equals(key.value))).getSingleOrNull();
    return row?.value;
  }

  Future<void> saveString(SettingsKey key, String? value) async {
    if (value == null) {
      deleteKey(key);
    }
    else {
      into(settings).insertOnConflictUpdate(SettingsCompanion.insert(key: key.value, value: value));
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

  Future<void> deleteKey(SettingsKey key) {
    return (delete(settings)..where((tbl) => tbl.key.equals(key.value))).go();
  }
}
