// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// **************************************************************************
// L10nMapperGenerator
// **************************************************************************

import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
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
      'unknownError' => unknownError,
      'home' => home,
      'calendar' => calendar,
      'logout' => logout,
      'login' => login,
      'register' => register,
      'username' => username,
      'password' => password,
      'confirmPassword' => confirmPassword,
      'required' => required,
      'passwordsDoNotMatch' => passwordsDoNotMatch,
      'dontHaveAnAccountRegister' => dontHaveAnAccountRegister,
      'backup' => backup,
      'databaseBackup' => databaseBackup,
      'databaseBackupDescription' => databaseBackupDescription,
      'save' => save,
      'restore' => restore,
      'cancel' => cancel,
      'delete' => delete,
      'add' => add,
      'jumpToToday' => jumpToToday,
      'day' => day,
      'week' => week,
      'twoWeeks' => twoWeeks,
      'month' => month,
      'addTimeblock' => addTimeblock,
      'editTimeblock' => editTimeblock,
      'endTimeMustBeAfterStartTime' => endTimeMustBeAfterStartTime,
      'timeblock' => timeblock,
      'deleteTimeblock' => deleteTimeblock,
      'deleteTimeblockConfirmation' => deleteTimeblockConfirmation,
      'titleHint' => titleHint,
      'pleaseEnterTitle' => pleaseEnterTitle,
      'date' => date,
      'start' => start,
      'end' => end,
      'recurrence' => recurrence,
      'doesNotRepeat' => doesNotRepeat,
      'repeatsDaily' => repeatsDaily,
      'repeatsWeekly' => repeatsWeekly,
      'endRecurrence' => endRecurrence,
      'noEndDate' => noEndDate,
      'endRecurrenceBeforeDate' => endRecurrenceBeforeDate,
      'color' => color,
      'projects' => projects,
      'project' => project,
      'addProject' => addProject,
      'editProject' => editProject,
      'deleteProject' => deleteProject,
      'deleteProjectConfirmation' => deleteProjectConfirmation,
      'projectName' => projectName,
      'projectNameHint' => projectNameHint,
      'pleaseEnterProjectName' => pleaseEnterProjectName,
      'selectProject' => selectProject,
      'pleaseSelectProject' => pleaseSelectProject,
      'addNewProject' => addNewProject,
      'additionalOptions' => additionalOptions,
      'overrideTitle' => overrideTitle,
      'overrideColor' => overrideColor,
      'noProjectsYet' => noProjectsYet,
      'settings' => settings,
      'serverUrl' => serverUrl,
      'serverSync' => serverSync,
      'enableServerSync' => enableServerSync,
      'syncNow' => syncNow,
      'syncSuccess' => syncSuccess,
      'syncFailed' => syncFailed,
      'never' => never,
      'account' => account,
      'syncInProgress' => syncInProgress,
      'editRecurringTimeblock' => editRecurringTimeblock,
      'editRecurringQuestion' => editRecurringQuestion,
      'allOccurrences' => allOccurrences,
      'onlyThisDay' => onlyThisDay,
      'addTask' => addTask,
      'editTask' => editTask,
      'taskTitle' => taskTitle,
      'taskDescription' => taskDescription,
      'timeblocksCount' => switch (args) {
          [final num count] => timeblocksCount(count),
          _ => throw ArgumentError('timeblocksCount requires 1 arguments'),
        },
      'errorPrefix' => switch (args) {
          [final String error] => errorPrefix(error),
          _ => throw ArgumentError('errorPrefix requires 1 arguments'),
        },
      'movedTimeblock' => switch (args) {
          [final String title, final String date, final String time] =>
            movedTimeblock(title, date, time),
          _ => throw ArgumentError('movedTimeblock requires 3 arguments'),
        },
      'lastSync' => switch (args) {
          [final String time] => lastSync(time),
          _ => throw ArgumentError('lastSync requires 1 arguments'),
        },
      'addingExceptionForThisDay' => switch (args) {
          [final String date] => addingExceptionForThisDay(date),
          _ => throw ArgumentError(
              'addingExceptionForThisDay requires 1 arguments'),
        },
      'showMoreTasks' => switch (args) {
          [final int count] => showMoreTasks(count),
          _ => throw ArgumentError('showMoreTasks requires 1 arguments'),
        },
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
