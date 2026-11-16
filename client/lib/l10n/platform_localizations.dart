import 'dart:ui';

import 'gen_l10n/app_localizations.dart';

/// The localizations of the platform locale, for code without a BuildContext
/// (e.g. background isolates or native menus)
AppLocalizations lookupPlatformLocalizations() {
  final locale = PlatformDispatcher.instance.locale;
  final isSupported = AppLocalizations.supportedLocales.any((supported) => supported.languageCode == locale.languageCode);
  return lookupAppLocalizations(isSupported ? Locale(locale.languageCode) : const Locale('en'));
}
