import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../timesheets/timesheet.dart';
import 'recordings_provider.dart';

typedef TimesheetQuery = ({DateTime from, DateTime to, String? projectHashId, Rounding rounding});

/// [Timesheet] of all recordings for the range, project and rounding of a [TimesheetQuery].
final timesheetProvider = Provider.family<AsyncValue<Timesheet>, TimesheetQuery>((ref, query) {
  return ref.watch(ownRecordingsProvider).whenData((recordings) => Timesheet.compute(
    recordings: recordings,
    from: query.from,
    to: query.to,
    projectHashId: query.projectHashId,
    rounding: query.rounding,
  ));
});

/// Currency symbol entered by the user. Null if none was entered, see [currencySymbol].
final currencyProvider = AsyncNotifierProvider<CurrencyNotifier, String?>(CurrencyNotifier.new);

class CurrencyNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() => ref.watch(AppDatabase.provider).settingsDao.loadString(SettingsKey.currency);

  Future<void> set(String? symbol) async {
    final value = symbol == null || symbol.trim().isEmpty ? null : symbol.trim();
    state = AsyncData(value);
    await ref.read(AppDatabase.provider).settingsDao.saveString(SettingsKey.currency, value);
  }
}

/// Currency symbol of the locale of the device, used while the user did not enter one.
String get defaultCurrencySymbol =>
    NumberFormat.simpleCurrency(locale: WidgetsBinding.instance.platformDispatcher.locale.toString()).currencySymbol;

/// The entered currency symbol or [defaultCurrencySymbol].
String currencySymbol(String? saved) => saved ?? defaultCurrencySymbol;

/// Rounding of the durations on the timesheets.
final roundingProvider = AsyncNotifierProvider<RoundingNotifier, Rounding>(RoundingNotifier.new);

class RoundingNotifier extends AsyncNotifier<Rounding> {
  @override
  Future<Rounding> build() async =>
      Rounding.parse(await ref.watch(AppDatabase.provider).settingsDao.loadString(SettingsKey.timesheetRounding));

  Future<void> set(Rounding rounding) async {
    state = AsyncData(rounding);
    await ref.read(AppDatabase.provider).settingsDao.saveString(SettingsKey.timesheetRounding, rounding.serialize());
  }
}
