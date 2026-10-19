import 'dart:convert';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'l10n/gen_l10n/app_localizations.dart';

/// Normalizes a DateTime to start of day (00:00:00.000).
DateTime normalizeDate(DateTime date) {
  return DateTime(date.year, date.month, date.day);
}

String calculateSyncIdHash<T>(UpdateCompanion<T> entry) {
  return sha256.convert(utf8.encode(entry.toString())).toString();
}

AppLocalizations getAppLocalizations([Locale? locale]) {
  final targetLocale = locale ?? PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(targetLocale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}