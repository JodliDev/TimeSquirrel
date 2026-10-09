import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

/// Calculates a sync ID hash for a database entry by serializing it to JSON.
String calculateSyncId(dynamic entry) {
  Map<String, dynamic> jsonMap;
  if (entry is Map<String, dynamic>) {
    jsonMap = Map<String, dynamic>.from(entry);
  } else if (entry is DataClass) {
    jsonMap = Map<String, dynamic>.from(entry.toJson());
  } else if (entry is UpdateCompanion) {
    jsonMap = <String, dynamic>{};
    for (final e in entry.toColumns(false).entries) {
      if (e.value is Variable) {
        final val = (e.value as Variable).value;
        if (val is DateTime) {
          jsonMap[e.key] = val.millisecondsSinceEpoch ~/ 1000;
        } else {
          jsonMap[e.key] = val;
        }
      }
    }
  } else {
    throw ArgumentError('Unsupported entry type: ${entry.runtimeType}');
  }

  // Remove metadata and autoincrement ID fields so the hash represents the entry contents
  jsonMap.remove('syncId');
  jsonMap.remove('sync_id');
  jsonMap.remove('lastChange');
  jsonMap.remove('last_change');
  jsonMap.remove('id');

  final sortedKeys = jsonMap.keys.toList()..sort();
  final sortedMap = <String, dynamic>{
    for (final k in sortedKeys) k: _normalizeJsonValue(jsonMap[k]),
  };
  final jsonString = jsonEncode(sortedMap);
  return sha256.convert(utf8.encode(jsonString)).toString();
}

dynamic _normalizeJsonValue(dynamic value) {
  if (value is DateTime) {
    return value.millisecondsSinceEpoch ~/ 1000;
  }
  if (value is Map) {
    final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in sortedKeys) k: _normalizeJsonValue(value[k])};
  }
  if (value is List) {
    return value.map(_normalizeJsonValue).toList();
  }
  return value;
}

/// Prepares an insertable entry for updating by removing `id`, `sync_id`, and `last_change`
/// so that the SQL BEFORE UPDATE trigger handles `last_change` and `sync_id` is preserved.
Insertable<D> prepareForUpdate<D>(Insertable<D> entry) {
  final rawColumns = Map<String, Expression>.from(entry.toColumns(false));
  rawColumns.remove('last_change');
  rawColumns.remove('sync_id');
  rawColumns.remove('id');
  return RawValuesInsertable(rawColumns);
}

/// Extracts the integer ID from an insertable database entry.
int getEntryId<D>(Insertable<D> entry) {
  final idExpr = entry.toColumns(false)['id'];
  if (idExpr is Variable) {
    final val = idExpr.value;
    if (val is int) return val;
  } else if (idExpr is Constant) {
    final val = idExpr.value;
    if (val is int) return val;
  }
  throw ArgumentError('Cannot extract valid non-null id from entry: $entry');
}
