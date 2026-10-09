import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

String calculateSyncId<T>(UpdateCompanion<T> entry) {
  return sha256.convert(utf8.encode(entry.toString())).toString();
}