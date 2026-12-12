import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// The first day of the week of each locale before it was changed, as stored by intl (0 is Monday), by locale name
final Map<String, int> _regionalFirstDayOfWeek = {};

/// The name of the date symbols of intl that [GlobalMaterialLocalizations] uses for [locale]
String _dateSymbolsLocale(Locale locale) {
  final localeName = Intl.canonicalizedLocale(locale.toString());
  return DateFormat.localeExists(localeName) ? localeName : locale.languageCode;
}

/// The first day of the week of the locale of [context], as [DateTime.weekday] (Sunday is 7).
/// Unlike `firstDayOfWeekOf()`, this ignores the first day of the week chosen in the settings.
int localeFirstDayOfWeekOf(BuildContext context) {
  final localeName = _dateSymbolsLocale(Localizations.localeOf(context));
  return (_regionalFirstDayOfWeek[localeName] ?? DateFormat.yMMMMEEEEd(localeName).dateSymbols.FIRSTDAYOFWEEK) + 1;
}

/// Provides the [GlobalMaterialLocalizations] of the locale, with [firstDayOfWeek] as first day of the week if it is set.
/// Replaces [GlobalMaterialLocalizations.delegate] in [MaterialApp.localizationsDelegates].
///
/// [MaterialLocalizations.firstDayOfWeekIndex] is read from the date symbols of intl, which are shared by the whole app.
/// So the first day of the week is changed there, and the date pickers and everything using `firstDayOfWeekOf()` follow it.
/// When [firstDayOfWeek] changes, the localizations are reloaded, so all widgets using them are rebuilt.
class FirstDayOfWeekMaterialLocalizationsDelegate extends LocalizationsDelegate<MaterialLocalizations> {
  /// As [DateTime.weekday]. Null to keep the first day of the week of the locale
  final int? firstDayOfWeek;

  const FirstDayOfWeekMaterialLocalizationsDelegate(this.firstDayOfWeek);

  @override
  bool isSupported(Locale locale) => GlobalMaterialLocalizations.delegate.isSupported(locale);

  @override
  Future<MaterialLocalizations> load(Locale locale) {
    // Loads the date symbols of intl too, so they are available below.
    // The future is synchronous, so then() stays synchronous and no frame is shown without localizations
    return GlobalMaterialLocalizations.delegate.load(locale).then((localizations) {
      final localeName = _dateSymbolsLocale(locale);
      final symbols = DateFormat.yMMMMEEEEd(localeName).dateSymbols;
      final regional = _regionalFirstDayOfWeek.putIfAbsent(localeName, () => symbols.FIRSTDAYOFWEEK);
      // intl counts from 0 for Monday, DateTime.weekday from 1
      symbols.FIRSTDAYOFWEEK = firstDayOfWeek == null ? regional : firstDayOfWeek! - DateTime.monday;
      return localizations;
    });
  }

  @override
  bool shouldReload(FirstDayOfWeekMaterialLocalizationsDelegate old) => old.firstDayOfWeek != firstDayOfWeek;
}
