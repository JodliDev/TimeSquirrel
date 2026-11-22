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
      'failedToCreateUser' => failedToCreateUser,
      'userIdAndTokenRequired' => userIdAndTokenRequired,
      'unknownError' => unknownError,
      'home' => home,
      'calendar' => calendar,
      'logout' => logout,
      'username' => username,
      'password' => password,
      'requiredText' => requiredText,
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
      'showFloatingNotification' => showFloatingNotification,
      'showFloatingNotificationDescription' =>
        showFloatingNotificationDescription,
      'startRecording' => startRecording,
      'stopRecording' => stopRecording,
      'floatingNotificationChannel' => floatingNotificationChannel,
      'floatingNotificationChannelDescription' =>
        floatingNotificationChannelDescription,
      'closeToTray' => closeToTray,
      'closeToTrayDescription' => closeToTrayDescription,
      'trayOpen' => trayOpen,
      'trayClose' => trayClose,
      'windowSettings' => windowSettings,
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
      'timeblockDescription' => timeblockDescription,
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
      'sync' => sync,
      'syncNotEnabled' => syncNotEnabled,
      'cloudSync' => cloudSync,
      'setUpSync' => setUpSync,
      'syncLocation' => syncLocation,
      'selfHosted' => selfHosted,
      'domainName' => domainName,
      'joinExisting' => joinExisting,
      'joinExistingDescription' => joinExistingDescription,
      'createNew' => createNew,
      'createNewDescription' => createNewDescription,
      'joinCodeInstructions' => joinCodeInstructions,
      'waitingForConfirmation' => waitingForConfirmation,
      'syncSetUpSuccess' => syncSetUpSuccess,
      'addDevice' => addDevice,
      'addDeviceDescription' => addDeviceDescription,
      'joinCode' => joinCode,
      'addDeviceSuccess' => addDeviceSuccess,
      'joinCodeInvalid' => joinCodeInvalid,
      'joinCodeExpired' => joinCodeExpired,
      'tooManyRequests' => tooManyRequests,
      'joinRequestNotApproved' => joinRequestNotApproved,
      'joinSync' => joinSync,
      'allow' => allow,
      'deny' => deny,
      'editRecurringTimeblock' => editRecurringTimeblock,
      'editRecurringQuestion' => editRecurringQuestion,
      'allOccurrences' => allOccurrences,
      'onlyThisDay' => onlyThisDay,
      'exceptionCannotChangeDay' => exceptionCannotChangeDay,
      'addTask' => addTask,
      'editTask' => editTask,
      'taskTitle' => taskTitle,
      'taskDescription' => taskDescription,
      'statistics' => statistics,
      'overview' => overview,
      'planVsActual' => planVsActual,
      'timesheet' => timesheet,
      'year' => year,
      'custom' => custom,
      'previousPeriod' => previousPeriod,
      'nextPeriod' => nextPeriod,
      'allProjects' => allProjects,
      'tracked' => tracked,
      'planned' => planned,
      'actual' => actual,
      'difference' => difference,
      'total' => total,
      'today' => today,
      'timePerProject' => timePerProject,
      'trackedTime' => trackedTime,
      'activity' => activity,
      'averagePerDay' => averagePerDay,
      'averageSession' => averageSession,
      'longestSession' => longestSession,
      'planAdherence' => planAdherence,
      'planAdherenceDescription' => planAdherenceDescription,
      'unplannedTime' => unplannedTime,
      'unplannedTimeDescription' => unplannedTimeDescription,
      'plannedVsActualPerProject' => plannedVsActualPerProject,
      'plannedVsActualOverTime' => plannedVsActualOverTime,
      'deviationPerProject' => deviationPerProject,
      'noDataForPeriod' => noDataForPeriod,
      'thisWeek' => thisWeek,
      'thisMonth' => thisMonth,
      'lastRecorded' => lastRecorded,
      'openTasks' => openTasks,
      'tasks' => tasks,
      'noTasks' => noTasks,
      'less' => less,
      'more' => more,
      'editRecording' => editRecording,
      'deleteRecording' => deleteRecording,
      'deleteRecordingConfirmation' => deleteRecordingConfirmation,
      'recordingRunning' => recordingRunning,
      'startTimeMustNotBeInFuture' => startTimeMustNotBeInFuture,
      'calDavAccess' => calDavAccess,
      'calDavAccessDescription' => calDavAccessDescription,
      'calDavDiscoveryUrl' => calDavDiscoveryUrl,
      'calDavAllCalendarsUrl' => calDavAllCalendarsUrl,
      'calDavNoAccessEntries' => calDavNoAccessEntries,
      'calDavAddAccess' => calDavAddAccess,
      'calDavAccessName' => calDavAccessName,
      'calDavUnnamedAccess' => calDavUnnamedAccess,
      'calDavDeleteAccess' => calDavDeleteAccess,
      'calDavDeleteAccessConfirmation' => calDavDeleteAccessConfirmation,
      'copy' => copy,
      'copiedToClipboard' => copiedToClipboard,
      'sessionIdRequired' => sessionIdRequired,
      'premiumStatus' => premiumStatus,
      'premiumStateFree' => premiumStateFree,
      'premiumStateDemo' => premiumStateDemo,
      'premiumStatePremium' => premiumStatePremium,
      'premiumFreeDescription' => premiumFreeDescription,
      'premiumDemoDescription' => premiumDemoDescription,
      'premiumPremiumDescription' => premiumPremiumDescription,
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
      'recordingSince' => switch (args) {
          [final String time] => recordingSince(time),
          _ => throw ArgumentError('recordingSince requires 1 arguments'),
        },
      'lastSync' => switch (args) {
          [final String time] => lastSync(time),
          _ => throw ArgumentError('lastSync requires 1 arguments'),
        },
      'serverSyncWithUrl' => switch (args) {
          [final String url] => serverSyncWithUrl(url),
          _ => throw ArgumentError('serverSyncWithUrl requires 1 arguments'),
        },
      'addDeviceConfirmation' => switch (args) {
          [final String name] => addDeviceConfirmation(name),
          _ =>
            throw ArgumentError('addDeviceConfirmation requires 1 arguments'),
        },
      'joinConfirmation' => switch (args) {
          [final String name] => joinConfirmation(name),
          _ => throw ArgumentError('joinConfirmation requires 1 arguments'),
        },
      'addingExceptionForThisDay' => switch (args) {
          [final String date] => addingExceptionForThisDay(date),
          _ => throw ArgumentError(
              'addingExceptionForThisDay requires 1 arguments'),
        },
      'hoursShort' => switch (args) {
          [final String hours] => hoursShort(hours),
          _ => throw ArgumentError('hoursShort requires 1 arguments'),
        },
      'calendarWeekShort' => switch (args) {
          [final int week] => calendarWeekShort(week),
          _ => throw ArgumentError('calendarWeekShort requires 1 arguments'),
        },
      'tasksDone' => switch (args) {
          [final int done, final int total] => tasksDone(done, total),
          _ => throw ArgumentError('tasksDone requires 2 arguments'),
        },
      'projectQuickStats' => switch (args) {
          [final String week, final String total] =>
            projectQuickStats(week, total),
          _ => throw ArgumentError('projectQuickStats requires 2 arguments'),
        },
      'calDavCalendarUrl' => switch (args) {
          [final String name] => calDavCalendarUrl(name),
          _ => throw ArgumentError('calDavCalendarUrl requires 1 arguments'),
        },
      'calDavValidUntil' => switch (args) {
          [final String date] => calDavValidUntil(date),
          _ => throw ArgumentError('calDavValidUntil requires 1 arguments'),
        },
      'premiumDemoDaysLeft' => switch (args) {
          [final int count] => premiumDemoDaysLeft(count),
          _ => throw ArgumentError('premiumDemoDaysLeft requires 1 arguments'),
        },
      'premiumDemoHoursLeft' => switch (args) {
          [final int count] => premiumDemoHoursLeft(count),
          _ => throw ArgumentError('premiumDemoHoursLeft requires 1 arguments'),
        },
      'premiumDemoEndsOn' => switch (args) {
          [final String date] => premiumDemoEndsOn(date),
          _ => throw ArgumentError('premiumDemoEndsOn requires 1 arguments'),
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
