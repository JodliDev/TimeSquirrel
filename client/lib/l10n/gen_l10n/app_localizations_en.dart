// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'TimeSquirrel';

  @override
  String get usernameAndPasswordRequired =>
      'Username and password are required';

  @override
  String get invalidUsernameOrPassword => 'Invalid username or password';

  @override
  String get usernameTooShort => 'Username should have at least 5 characters';

  @override
  String get usernameNoSpecialCharacters =>
      'Username should use no special characters';

  @override
  String get passwordTooShort => 'Password should have at least 8 characters';

  @override
  String get failedToCreateUser => 'Failed to create user';

  @override
  String get userIdAndTokenRequired => 'userId and token are required';

  @override
  String get failedToLogin => 'Failed to login';

  @override
  String get failedToRegister => 'Failed to register';
}
