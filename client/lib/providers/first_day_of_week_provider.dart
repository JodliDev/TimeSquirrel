import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/database.dart';

/// The first day of the week the user chose, as [DateTime.weekday]. Null to use the one of the locale.
/// Applied to the localizations of the app (see `FirstDayOfWeekMaterialLocalizationsDelegate`), so it is read with
/// `firstDayOfWeekOf()` like the first day of the week of the locale.
final firstDayOfWeekProvider = AsyncNotifierProvider<FirstDayOfWeekNotifier, int?>(FirstDayOfWeekNotifier.new);

class FirstDayOfWeekNotifier extends AsyncNotifier<int?> {
  @override
  Future<int?> build() async {
    final saved = await ref.watch(AppDatabase.provider).settingsDao.loadInt(SettingsKey.firstDayOfWeek);
    return saved != null && saved >= DateTime.monday && saved <= DateTime.sunday ? saved : null;
  }

  /// Sets the first day of the week ([weekday] as [DateTime.weekday]), or null to use the one of the locale
  Future<void> set(int? weekday) async {
    state = AsyncData(weekday);
    await ref.read(AppDatabase.provider).settingsDao.saveInt(SettingsKey.firstDayOfWeek, weekday);
  }
}
