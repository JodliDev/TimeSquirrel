// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// L10nMapperGenerator
// **************************************************************************

import 'package:client/l10n/gen_l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';

extension BuildContextExtension on BuildContext {
  AppLocalizations get _localizations => AppLocalizations.of(this)!;
  AppLocalizations get l10n => _localizations;
  Locale get locale => Localizations.localeOf(this);
  String? parseL10n(String translationKey, {List<Object>? arguments}) {
    final localizations = AppLocalizations.of(this)!;
    return localizations.parseL10n(translationKey, arguments: arguments);
  }
}

extension AppLocalizationsExtension on AppLocalizations {
  Object? lookupKey(String key, [List<Object>? args]) {
    return switch (key) {
      'localeName' => localeName,
      'appTitle' => appTitle,
      'usernameAndPasswordRequired' => usernameAndPasswordRequired,
      'invalidUsernameOrPassword' => invalidUsernameOrPassword,
      'usernameTooShort' => usernameTooShort,
      'usernameNoSpecialCharacters' => usernameNoSpecialCharacters,
      'passwordTooShort' => passwordTooShort,
      'failedToCreateUser' => failedToCreateUser,
      'userIdAndTokenRequired' => userIdAndTokenRequired,
      'failedToLogin' => failedToLogin,
      'failedToRegister' => failedToRegister,
      _ => null,
    };
  }

  String? parseL10n(String translationKey, {List<Object>? arguments}) {
    final result = lookupKey(translationKey, arguments);
    if (result == null) {
      return null;
    }
    return result as String;
  }
}
