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
  String get failedToCreateUser => 'Failed to create user';

  @override
  String get userIdAndTokenRequired => 'userId and token are required';

  @override
  String get unknownError => 'Unknown error';

  @override
  String get home => 'Home';

  @override
  String get calendar => 'Calendar';

  @override
  String get hideRecordingControls => 'Hide recording controls';

  @override
  String get showRecordingControls => 'Show recording controls';

  @override
  String get previousPage => 'Previous';

  @override
  String get nextPage => 'Next';

  @override
  String get planning => 'Planning';

  @override
  String get recording => 'Recording';

  @override
  String get timeblocks => 'Timeblocks';

  @override
  String get recordings => 'Recordings';

  @override
  String get logout => 'Logout';

  @override
  String get username => 'Username';

  @override
  String get password => 'Password';

  @override
  String get requiredText => 'Required';

  @override
  String get dontHaveAnAccountRegister => 'Don\'t have an account? Register';

  @override
  String get backup => 'Backup';

  @override
  String get databaseBackup => 'Database backup';

  @override
  String get databaseBackupDescription =>
      'Here, you can save the database to a file or restore a created backup.';

  @override
  String get save => 'Save';

  @override
  String get restore => 'Restore';

  @override
  String get cancel => 'Cancel';

  @override
  String get delete => 'Delete';

  @override
  String get add => 'Add';

  @override
  String get jumpToToday => 'Jump to Today';

  @override
  String get day => 'Day';

  @override
  String get week => 'Week';

  @override
  String get twoWeeks => '2 Weeks';

  @override
  String get month => 'Month';

  @override
  String timeblocksCount(num count) {
    final intl.NumberFormat countNumberFormat = intl.NumberFormat.compact(
      locale: localeName,
    );
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString timeblocks',
      one: '1 timeblock',
    );
    return '$_temp0';
  }

  @override
  String errorPrefix(String error) {
    return 'Error: $error';
  }

  @override
  String get addTimeblock => 'Add Timeblock';

  @override
  String get editTimeblock => 'Edit Timeblock';

  @override
  String movedTimeblock(String title, String date, String time) {
    return 'Moved \"$title\" to $date at $time';
  }

  @override
  String get endTimeMustBeAfterStartTime =>
      'End time must be after starting time.';

  @override
  String get timeblock => 'Timeblock';

  @override
  String get deleteTimeblock => 'Delete Timeblock';

  @override
  String get deleteTimeblockConfirmation =>
      'Are you sure you want to delete this timeblock?';

  @override
  String get titleHint => 'e.g. Team Standup, Focus Time';

  @override
  String get pleaseEnterTitle => 'Please enter a title';

  @override
  String get date => 'Date';

  @override
  String get start => 'Start';

  @override
  String get end => 'End';

  @override
  String get recurrence => 'Recurrence';

  @override
  String get doesNotRepeat => 'Does not repeat';

  @override
  String get repeatsDaily => 'Repeats Daily';

  @override
  String get repeatsWeekly => 'Repeats Weekly';

  @override
  String get repeatsMonthly => 'Repeats Monthly';

  @override
  String repeatsOn(String days) {
    return 'Repeats on $days';
  }

  @override
  String get endRecurrence => 'End Recurrence';

  @override
  String get noEndDate => 'No end date';

  @override
  String get timeblockReminder => 'Reminder';

  @override
  String get timeblockReminderDescription =>
      'Shows a notification when this timeblock starts';

  @override
  String get timeblockRemindersChannel => 'Timeblock reminders';

  @override
  String get timeblockRemindersChannelDescription =>
      'Reminds you when a timeblock starts';

  @override
  String get startRecording => 'Start recording';

  @override
  String get stopRecording => 'Stop recording';

  @override
  String get floatingNotificationChannel => 'Current project';

  @override
  String get floatingNotificationChannelDescription =>
      'Shows the current project and the running time';

  @override
  String get closeToTray => 'Close into tray';

  @override
  String get closeToTrayDescription =>
      'Keep TimeSquirrel running in the tray when the main window is closed';

  @override
  String get hideFloatingNotification => 'Hide floating notification';

  @override
  String get hideFloatingNotificationDescription =>
      'Otherwise, it shows the active timeblock or the running recording, with a button to start or stop recording';

  @override
  String get trialEndedTitle => 'Thanks for trying Pro!';

  @override
  String get trialEndedText =>
      'Most of TimeSquirrel is free, so you will probably not miss anything.\n\nBut if you can afford it, please consider supporting this open source project.';

  @override
  String get trialEndedDismiss => 'Thank you!';

  @override
  String get trialEndedSupport => 'Support TimeSquirrel';

  @override
  String get noActiveTimeblock => 'No active timeblock';

  @override
  String get trayOpen => 'Open';

  @override
  String get trayClose => 'Close';

  @override
  String get windowSettings => 'Window';

  @override
  String recordingSince(String time) {
    return 'Recording since $time';
  }

  @override
  String get endRecurrenceBeforeDate =>
      'End recurrence must not be before the start date';

  @override
  String get color => 'Color';

  @override
  String get projects => 'Projects';

  @override
  String get project => 'Project';

  @override
  String get addProject => 'Add Project';

  @override
  String get editProject => 'Edit Project';

  @override
  String get deleteProject => 'Delete Project';

  @override
  String get deleteProjectConfirmation =>
      'Are you sure you want to delete this project?';

  @override
  String get projectName => 'Project Name';

  @override
  String get defaultPaymentType => 'Default payment';

  @override
  String get paymentTypeNone => 'No payment';

  @override
  String get paymentTypeHourly => 'Hourly';

  @override
  String get paymentTypePerTask => 'Per task';

  @override
  String get hourlyRate => 'Hourly rate';

  @override
  String get paymentPerTask => 'Payment per task';

  @override
  String changePaymentType(String type) {
    return 'Payment: $type';
  }

  @override
  String get projectNameHint => 'e.g. Work, Personal, Study';

  @override
  String get pleaseEnterProjectName => 'Please enter a project name';

  @override
  String get nothingActive => 'Nothing active';

  @override
  String get selectProject => 'Select Project';

  @override
  String get pleaseSelectProject => 'Please select a project';

  @override
  String get addNewProject => 'Add new project...';

  @override
  String get additionalOptions => 'Additional Options';

  @override
  String get timeblockDescription => 'Description';

  @override
  String get noProjectsYet => 'No projects yet';

  @override
  String get settings => 'Settings';

  @override
  String get serverUrl => 'Server URL';

  @override
  String get serverSync => 'Server Sync';

  @override
  String get enableServerSync => 'Enable server sync';

  @override
  String get syncNow => 'Sync Now';

  @override
  String get syncFailed => 'Sync failed';

  @override
  String lastSync(String time) {
    return 'Last sync: $time';
  }

  @override
  String get never => 'Never';

  @override
  String get account => 'Account';

  @override
  String get syncInProgress => 'Sync already in progress';

  @override
  String get sync => 'Sync';

  @override
  String get syncNotEnabled => 'Sync not enabled';

  @override
  String get cloudSync => 'Cloud sync';

  @override
  String serverSyncWithUrl(String url) {
    return 'Server sync ($url)';
  }

  @override
  String get setUpSync => 'Set up sync';

  @override
  String get selfHosted => 'Self hosted';

  @override
  String get domainName => 'Domain name';

  @override
  String get joinExisting => 'Join existing';

  @override
  String get joinExistingDescription =>
      'Use the synced data of one of your other devices';

  @override
  String get createNew => 'Create new';

  @override
  String get createNewDescription => 'Start syncing the data of this device';

  @override
  String get createNewConfirmation =>
      'Do you want to create a new sync account? The data of this device will then be synced with the server.';

  @override
  String get syncSetUpSuccessTitle => 'Sync is set up';

  @override
  String get syncSetUpSuccessDevices =>
      'Connect other devices via: Settings > Set up sync > Add device.';

  @override
  String get syncSetUpSuccessEmail =>
      'You can add an email address for recovery in: Settings > Set up sync.';

  @override
  String get syncSetUpSuccessCalendars =>
      'Connect calendars via CalDAV in: Settings > Set up sync.';

  @override
  String get syncSetUpSuccessTeams =>
      'You can now set up teams and share projects with others.';

  @override
  String get syncSetUpSuccessCloudTrial =>
      'Please note: Cloud sync is only free for the first two weeks.';

  @override
  String get joinCodeInstructions =>
      'Enter this code on another device via Settings > Sync > Set up sync > Add device';

  @override
  String get waitingForConfirmation => 'Waiting for confirmation…';

  @override
  String get addDevice => 'Add device';

  @override
  String get addDeviceDescription =>
      'Give another device access to your synced data. Select \"Join existing\" on the other device to get a code.';

  @override
  String get addDeviceInstructions =>
      'On your other device, get its code via:\nSettings > Set up sync > Join existing > Via another device';

  @override
  String get joinCode => 'Code';

  @override
  String get addDeviceSuccess => 'Device was added';

  @override
  String get joinCodeInvalid =>
      'The code is invalid, expired or was already used. If you did not enter it yourself before, deny the request on the new device.';

  @override
  String get joinCodeExpired => 'The request expired. Please try again';

  @override
  String get tooManyRequests => 'Too many attempts. Please try again later';

  @override
  String get joinRequestNotApproved => 'The request was not approved yet';

  @override
  String addDeviceConfirmation(String name) {
    return 'Do you want to give \"$name\" access to your synced data?';
  }

  @override
  String get joinSync => 'Join sync';

  @override
  String joinConfirmation(String name) {
    return '\"$name\" approved your request. Do you want to use its synced data? Only continue if this is your device.';
  }

  @override
  String get allow => 'Allow';

  @override
  String get deny => 'Deny';

  @override
  String get disconnectSync => 'Disconnect current sync';

  @override
  String get disconnectSyncConfirmation =>
      'No data is deleted from the server or from this device. But if this is your last connected device and you did not provide an email address, you might lose access to your sync account permanently.';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get syncDisconnected => 'Sync was disconnected';

  @override
  String get syncDisconnectedSessionNotDeleted =>
      'Sync was disconnected, but the server could not be reached. Remove this device via \"Connected devices\" on another device.';

  @override
  String get connectedDevices => 'Connected devices';

  @override
  String get connectedDevicesDescription =>
      'Devices that have access to your synced data. Remove devices that you do not use anymore or that were lost.';

  @override
  String get thisDevice => 'This device';

  @override
  String get unknownDevice => 'Unknown device';

  @override
  String get removeDevice => 'Remove device';

  @override
  String removeDeviceConfirmation(String name) {
    return '\"$name\" will not be able to sync anymore. Its local data is not deleted. Are you sure?';
  }

  @override
  String get syncEmail => 'Email address (optional)';

  @override
  String get syncEmailDescription =>
      'Only used to restore your account or to inform you about security breaches.';

  @override
  String get syncEmailSaved => 'Email address was saved';

  @override
  String get emailInvalid => 'The email address is invalid';

  @override
  String get emailAlreadyExists =>
      'This email address is already used by another account';

  @override
  String get deviceName => 'Device name';

  @override
  String get deviceNameDescription =>
      'Helps you to recognize this device easily';

  @override
  String get joinMethod => 'How do you want to connect?';

  @override
  String get joinViaDevice => 'Via another device';

  @override
  String get joinViaDeviceDescription =>
      'Confirm a code on one of your connected devices';

  @override
  String get joinViaEmail => 'Via email';

  @override
  String get joinViaEmailDescription =>
      'Receive a code at the email address of your sync account';

  @override
  String get email => 'Email address';

  @override
  String get sendCode => 'Send code';

  @override
  String joinEmailCodeInstructions(String email) {
    return 'Enter the code that was just sent to $email.';
  }

  @override
  String get connect => 'Connect';

  @override
  String get emailUnknown => 'No sync account uses this email address';

  @override
  String get emailSendFailed =>
      'The email could not be sent. Please try again later';

  @override
  String get joinCodeWrong => 'The code is wrong';

  @override
  String get editRecurringTimeblock => 'Edit Recurring Timeblock';

  @override
  String get editRecurringQuestion =>
      'Do you want to edit all occurrences or only the one for this specific day?';

  @override
  String get allOccurrences => 'All occurrences';

  @override
  String get onlyThisDay => 'Only this day';

  @override
  String get exceptionCannotChangeDay =>
      'Exceptions of recurring timeblocks can only be moved within their day.';

  @override
  String addingExceptionForThisDay(String date) {
    return 'This will add an exception for $date';
  }

  @override
  String get addTask => 'Add Task';

  @override
  String get editTask => 'Edit Task';

  @override
  String get deleteTask => 'Delete Task';

  @override
  String get deleteTaskConfirmation =>
      'Are you sure you want to delete this task?';

  @override
  String get taskTitle => 'Title';

  @override
  String get taskDescription => 'Description';

  @override
  String get taskDescriptionMarkdownHint => 'Supports Markdown';

  @override
  String get taskDescriptionDoubleTapToEdit => 'Double tap to edit';

  @override
  String get noTaskDescription => 'No description';

  @override
  String get markdownWrite => 'Write';

  @override
  String get markdownBold => 'Bold';

  @override
  String get markdownItalic => 'Italic';

  @override
  String get markdownHeading => 'Heading';

  @override
  String get markdownBulletList => 'Bulleted list';

  @override
  String get markdownNumberedList => 'Numbered list';

  @override
  String get markdownChecklist => 'Checklist';

  @override
  String get markdownLink => 'Link';

  @override
  String get markdownCode => 'Code';

  @override
  String get markdownQuote => 'Quote';

  @override
  String get markdownPreview => 'Preview';

  @override
  String get taskBeginDate => 'Begin date';

  @override
  String get clearTaskBeginDate => 'Remove begin date';

  @override
  String get taskDueDate => 'Due date';

  @override
  String get clearTaskDueDate => 'Remove due date';

  @override
  String taskDueOn(String date) {
    return 'Due $date';
  }

  @override
  String taskOverdue(String date) {
    return 'Was due $date';
  }

  @override
  String get taskReminder => 'Reminder';

  @override
  String get clearTaskReminder => 'Remove reminder';

  @override
  String get markTaskDone => 'Mark as done';

  @override
  String get taskRemindersChannel => 'Task reminders';

  @override
  String get taskRemindersChannelDescription =>
      'Reminds you of tasks at the time you set';

  @override
  String get openAppToScheduleNotifications =>
      'Open TimeSquirrel so your upcoming reminders and timeblock notifications stay scheduled';

  @override
  String taskBeginsOn(String date) {
    return 'Begins $date';
  }

  @override
  String get taskPriority => 'Priority';

  @override
  String taskPriorityLevel(String level) {
    return '$level priority';
  }

  @override
  String get taskPriorityNone => 'None';

  @override
  String get taskPriorityLow => 'Low';

  @override
  String get taskPriorityMedium => 'Medium';

  @override
  String get taskPriorityHigh => 'High';

  @override
  String get taskTags => 'Tags';

  @override
  String get addTaskTagHint => 'Type a tag and press Enter';

  @override
  String get removeTaskTag => 'Remove tag';

  @override
  String get statistics => 'Statistics';

  @override
  String get overview => 'Overview';

  @override
  String get planVsActual => 'Plan vs. Actual';

  @override
  String get timesheet => 'Timesheet';

  @override
  String get year => 'Year';

  @override
  String get custom => 'Custom';

  @override
  String get allProjects => 'All projects';

  @override
  String get tracked => 'Tracked';

  @override
  String get planned => 'Planned';

  @override
  String get actual => 'Actual';

  @override
  String get difference => 'Difference';

  @override
  String get total => 'Total';

  @override
  String get today => 'Today';

  @override
  String get timePerProject => 'Time per project';

  @override
  String get trackedTime => 'Tracked time';

  @override
  String get activity => 'Activity';

  @override
  String get averagePerDay => 'Average per day';

  @override
  String get averageSession => 'Average session';

  @override
  String get longestSession => 'Longest session';

  @override
  String get planAdherence => 'Plan adherence';

  @override
  String get planAdherenceDescription =>
      'Planned time spent on the planned project';

  @override
  String get unplannedTime => 'Unplanned time';

  @override
  String get unplannedTimeDescription =>
      'Tracked time outside of any timeblock';

  @override
  String get plannedVsActualPerProject => 'Planned vs. actual per project';

  @override
  String get plannedVsActualOverTime => 'Planned vs. actual over time';

  @override
  String get timesheets => 'Timesheets';

  @override
  String get hours => 'Hours';

  @override
  String get earnings => 'Earnings';

  @override
  String get entries => 'Entries';

  @override
  String get rates => 'Rates';

  @override
  String get earningsPerProject => 'Earnings per project';

  @override
  String get effectiveRatePerProject => 'Effective rate per project';

  @override
  String get effectiveRatePerProjectDescription =>
      'Hourly and per-task rates are based on the tracked time of that kind of work';

  @override
  String get rounding => 'Rounding';

  @override
  String get noRounding => 'No rounding';

  @override
  String changeRoundingMethod(String method) {
    return 'Round: $method';
  }

  @override
  String get roundNearest => 'To nearest';

  @override
  String get roundUp => 'Up';

  @override
  String get roundDown => 'Down';

  @override
  String get billed => 'Billed';

  @override
  String get earned => 'Earned';

  @override
  String get unpaid => 'Unpaid';

  @override
  String get effectiveRate => 'Effective rate';

  @override
  String get effectiveRateDescription =>
      'Earnings per tracked hour, including unpaid time';

  @override
  String get paidTime => 'Paid time';

  @override
  String get paidTimeDescription =>
      'Share of the tracked time that is paid hourly or per task';

  @override
  String get time => 'Time';

  @override
  String get duration => 'Duration';

  @override
  String get rate => 'Rate';

  @override
  String get amount => 'Amount';

  @override
  String get noDescription => 'No description';

  @override
  String get exportTimesheet => 'Export';

  @override
  String get exportToCsv => 'Export to CSV';

  @override
  String get exportToPdf => 'Export to PDF';

  @override
  String get timesheetSaved => 'Timesheet saved';

  @override
  String pageOf(int page, int pages) {
    return 'Page $page of $pages';
  }

  @override
  String createdOn(String date) {
    return 'Created on $date';
  }

  @override
  String roundedTo(String method, int minutes) {
    return 'Durations rounded to $minutes min ($method)';
  }

  @override
  String get currencySymbol => 'Currency symbol';

  @override
  String get currencySymbolDescription =>
      'Shown with the earnings on the timesheets';

  @override
  String get firstDayOfWeek => 'First day of the week';

  @override
  String get firstDayOfWeekDescription =>
      'Used by the calendar, statistics, timesheets and date pickers';

  @override
  String firstDayOfWeekRegionDefault(String weekday) {
    return 'Regional default ($weekday)';
  }

  @override
  String ratePerHour(String amount) {
    return '$amount/h';
  }

  @override
  String ratePerTask(String amount) {
    return '$amount/task';
  }

  @override
  String minutesShort(int minutes) {
    return '$minutes min';
  }

  @override
  String get recordingDescription => 'Description';

  @override
  String get payment => 'Payment';

  @override
  String get planFlow => 'Where planned time went';

  @override
  String get planFlowDescription =>
      'Flow from planned to tracked time per project';

  @override
  String get notTracked => 'Not tracked';

  @override
  String get deviationPerProject => 'Deviation per project';

  @override
  String get noDataForPeriod => 'No data for this period';

  @override
  String hoursShort(String hours) {
    return '$hours h';
  }

  @override
  String calendarWeekShort(int week) {
    return 'CW $week';
  }

  @override
  String get thisWeek => 'This week';

  @override
  String get thisMonth => 'This month';

  @override
  String get lastRecorded => 'Last recorded';

  @override
  String get openTasks => 'Open tasks';

  @override
  String get tasks => 'Tasks';

  @override
  String tasksDone(int done, int total) {
    return '$done / $total tasks';
  }

  @override
  String get noTasks => 'No tasks';

  @override
  String projectQuickStats(String week, String total) {
    return '$week h this week · $total h total';
  }

  @override
  String get less => 'Less';

  @override
  String get more => 'More';

  @override
  String get addRecording => 'Add Recording';

  @override
  String get editRecording => 'Edit Recording';

  @override
  String get deleteRecording => 'Delete Recording';

  @override
  String get deleteRecordingConfirmation =>
      'Are you sure you want to delete this recording?';

  @override
  String get recordingRunning => 'Running';

  @override
  String get startTimeMustNotBeInFuture =>
      'Start time must not be in the future.';

  @override
  String get calDavAccess => 'CalDAV Access';

  @override
  String get calDavAccessDescription =>
      'Calendar apps can show and change your timeblocks. Use one of the following URLs together with the username and password of an access entry.';

  @override
  String get calDavDiscoveryUrl => 'Server (automatic discovery)';

  @override
  String get calDavMoreUrls => 'More URLs';

  @override
  String get calDavAllCalendarsUrl => 'All calendars';

  @override
  String calDavCalendarUrl(String name) {
    return 'Calendar \"$name\"';
  }

  @override
  String get calDavNoAccessEntries => 'No access entries yet';

  @override
  String get calDavAddAccess => 'Add access';

  @override
  String get calDavAccessName => 'Name';

  @override
  String get calDavUnnamedAccess => 'Unnamed access';

  @override
  String calDavValidUntil(String date) {
    return 'Valid until $date (extended on use)';
  }

  @override
  String get calDavDeleteAccess => 'Delete CalDAV access';

  @override
  String get calDavDeleteAccessConfirmation =>
      'Calendar apps using this access will no longer be able to sync. Are you sure?';

  @override
  String get copy => 'Copy';

  @override
  String get copiedToClipboard => 'Copied to clipboard';

  @override
  String get sessionIdRequired => 'sessionId is required';

  @override
  String get premiumStatus => 'Pro status';

  @override
  String get premiumStateFree => 'Free';

  @override
  String get premiumStateDemo => 'Trial';

  @override
  String get premiumStatePremium => 'Pro';

  @override
  String get premiumFreeDescription =>
      'This is an open source passion project. Please consider supporting it.';

  @override
  String get premiumDemoDescription =>
      'All pro features are unlocked during the trial period.';

  @override
  String get premiumPremiumDescription =>
      'All pro features are unlocked. Thank you for supporting TimeSquirrel!';

  @override
  String premiumDemoDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days left',
      one: '1 day left',
    );
    return '$_temp0';
  }

  @override
  String premiumDemoHoursLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours left',
      one: '1 hour left',
    );
    return '$_temp0';
  }

  @override
  String premiumDemoEndsOn(String date) {
    return 'Ends on $date';
  }

  @override
  String get shop => 'Shop';

  @override
  String get shopHeaderTitle => 'Support TimeSquirrel';

  @override
  String shopHeaderText(String openSource) {
    return 'TimeSquirrel is $openSource and developed as a passion project. Please consider supporting its development.';
  }

  @override
  String get shopHeaderOpenSource => 'open source';

  @override
  String get shopPlanDevice => 'This platform';

  @override
  String shopPlanDeviceSummary(String platform) {
    return 'Pro on $platform';
  }

  @override
  String get shopPlanSync => 'All synced devices';

  @override
  String get shopPlanSyncSummary => '+ Pro on all your synced devices';

  @override
  String get shopPlanCloud => 'Cloud sync';

  @override
  String get shopPlanCloudSummary => '+ Cloud sync, no own server needed';

  @override
  String shopPlanTeam5(int count) {
    return 'Team of up to $count';
  }

  @override
  String shopPlanTeam5Summary(int count) {
    return '+ For your team of up to $count members';
  }

  @override
  String get shopPlanTeam => 'Team of any size';

  @override
  String get shopPlanTeamSummary => '+ For any number of members';

  @override
  String get shopPlanActive => 'Active';

  @override
  String get shopPlanIncluded => 'Included';

  @override
  String get shopThankYou => 'Thank you for supporting this project!';

  @override
  String get shopActiveLifetime => 'Your purchase is valid forever.';

  @override
  String get shopProvidedByOtherPurchase =>
      'This is already included in another one of your purchases.';

  @override
  String get shopNoPackages =>
      'There is nothing available for purchase right now.';

  @override
  String get shopLoadingFailed =>
      'The shop could not be loaded. Please check your internet connection.';

  @override
  String get retry => 'Retry';

  @override
  String get shopPackageLifetime => 'Lifetime';

  @override
  String get shopPackageAnnual => 'Yearly';

  @override
  String get shopPackageSixMonth => '6 months';

  @override
  String get shopPackageThreeMonth => '3 months';

  @override
  String get shopPackageTwoMonth => '2 months';

  @override
  String get shopPackageMonthly => 'Monthly';

  @override
  String get shopPackageWeekly => 'Weekly';

  @override
  String get shopPackageWebLink => 'Purchase';

  @override
  String get shopPackageWebLinkDescription =>
      'Opens the purchase page in your browser';

  @override
  String shopPurchaseFailed(String error) {
    return 'The purchase failed: $error';
  }

  @override
  String get shopPurchasePending =>
      'Your purchase has not been completed yet. Once it is completed, it will be detected automatically.';

  @override
  String get shopCheckPurchase => 'Check again';

  @override
  String get shopPurchaseExpired => 'The purchase was not completed.';

  @override
  String get shopRestore => 'Restore purchases';

  @override
  String shopRestoreFailed(String error) {
    return 'The purchases could not be restored: $error';
  }

  @override
  String get shopRestored => 'Your purchases were restored.';

  @override
  String get shopNothingToRestore => 'No active purchases were found.';

  @override
  String get shopPurchaseId => 'Purchase ID';

  @override
  String get shopPurchaseIdDescription =>
      'Keep this ID to restore your purchases after reinstalling the app.';

  @override
  String get shopRestoreDialogTitle => 'Restore purchases';

  @override
  String get shopRestoreDialogDescription =>
      'Enter the purchase ID of your previous installation.';

  @override
  String get shopInvalidPurchaseId =>
      'This purchase ID is not valid for this device.';

  @override
  String get shopReplaceActiveTitle => 'Replace active purchase?';

  @override
  String get shopReplaceActiveDescription =>
      'The current purchase ID has an active purchase. It will be lost unless you keep the current purchase ID. Continue anyway?';

  @override
  String get shopSaveIdTitle => 'Save your purchase ID';

  @override
  String get shopSaveIdDescription =>
      'Your purchase is linked to the following purchase ID. Store it in a safe place: you will need it to restore your purchase after reinstalling the app.';

  @override
  String get close => 'Close';

  @override
  String get ok => 'OK';

  @override
  String get buyPro => 'Get Pro';

  @override
  String get managePro => 'Manage Pro';

  @override
  String get proThisPlatform => 'This platform';

  @override
  String get proAllSyncedDevices => 'All synced devices';

  @override
  String get proDeviceStoreDescription =>
      'Unlocks Pro on a single platform with a one-time purchase. It is valid on this device and on other devices of the same platform that use the same store account.';

  @override
  String proDeviceDescription(String platform) {
    return 'Unlocks Pro on every device on $platform.';
  }

  @override
  String get proSyncDescription =>
      'Unlocks Pro on all devices that are synced with this account, on every platform.';

  @override
  String get proActiveDevice =>
      'Pro is active on this device. Thank you for your support!';

  @override
  String get proActiveSync =>
      'Pro is active on all synced devices. Thank you for your support!';

  @override
  String get proTeamDescription =>
      'Unlocks Pro for every member of your team, on all of their devices.';

  @override
  String get proTeamCloudDescription =>
      'Unlocks Cloud sync and Pro for every member of your team, on all of their devices.';

  @override
  String proTeam5Description(int count) {
    return 'Unlocks Pro for every member of your team, on all of their devices, as long as the team has no more than $count members.';
  }

  @override
  String proTeam5CloudDescription(int count) {
    return 'Unlocks Cloud sync and Pro for every member of your team, on all of their devices, as long as the team has no more than $count members.';
  }

  @override
  String proTeam5TooManyMembers(int count) {
    return 'Your team has $count members, so this plan does not unlock anything for it. Choose a team of any size instead.';
  }

  @override
  String get proActiveTeam =>
      'Pro is active for every member of your team. Thank you for your support!';

  @override
  String get proActiveTeamCloud =>
      'Cloud sync and Pro are unlocked for every member of your team. Thank you for your support!';

  @override
  String proUnlockForPlatform(String platform) {
    return 'Unlock Pro only for $platform';
  }

  @override
  String get proYearly => 'Yearly';

  @override
  String get proLifetime => 'Lifetime';

  @override
  String get proMonthly => 'Monthly';

  @override
  String proSave(int percent) {
    return 'Save $percent %';
  }

  @override
  String get proRestore => 'Restore purchases';

  @override
  String get proRestored => 'Purchases restored';

  @override
  String get proNothingRestored => 'No active purchase found';

  @override
  String get proPurchaseId => 'Purchase ID';

  @override
  String get proAppUserIdDescription =>
      'Please keep this ID. You need it to restore your purchase if you reinstall the app or lose your data.';

  @override
  String get proSaveAppUserIdTitle => 'Save your purchase ID';

  @override
  String proSaveAppUserIdDescription(String platform) {
    return 'Thank you for your purchase! On $platform, purchases cannot be restored automatically. Keep this ID in a safe place: You need it to restore Pro if you reinstall the app or lose your data.';
  }

  @override
  String get proAppUserIdSaved => 'I saved it';

  @override
  String proRestoreWithAppUserIdDescription(String platform) {
    return 'Enter the purchase ID that was shown after your purchase on $platform.';
  }

  @override
  String proWrongAppUserId(String platform) {
    return 'This is not a purchase ID of $platform';
  }

  @override
  String get proBuyInBrowser =>
      'The purchase is completed in your browser. The status is updated when you return to the app.';

  @override
  String get proUnavailable =>
      'Purchases are not available in this version of the app.';

  @override
  String get proNoPackages =>
      'No purchase options are available at the moment.';

  @override
  String get syncing => 'Syncing…';

  @override
  String get synced => 'Synced';

  @override
  String get errorUnknown => 'An unknown error occurred on the server';

  @override
  String get errorNoPermission =>
      'This device is no longer connected to the sync account. Please set up sync again';

  @override
  String get errorPaymentExpired => 'Your cloud sync subscription has expired';

  @override
  String get errorPaymentCheckFailed =>
      'The purchase could not be verified. Please try again later';

  @override
  String get errorInvalidInput => 'The server received invalid data';

  @override
  String get purchaseIdUsedByTeam =>
      'This purchase is used by a team. Only the team member who added it to the team can use it for their sync account';

  @override
  String get cloudUsePurchase => 'Activate purchase';

  @override
  String get purchaseActivateAccountTitle => 'Use purchase for sync account?';

  @override
  String get purchaseActivateAccountMessage =>
      'All devices of your sync account can then use your purchase. Any existing purchase in the account is replaced.';

  @override
  String get purchaseActivatedAccount =>
      'Your sync account now uses your purchase';

  @override
  String get purchaseActivateTeamTitle => 'Use subscription for team?';

  @override
  String get purchaseActivateTeamMessage =>
      'All members of your team can then use your team subscription. If the team uses another subscription, it is replaced. If you leave the team, the team loses your subscription.';

  @override
  String get purchaseActivatedTeam =>
      'Your team now uses your team subscription';

  @override
  String get purchaseActivate => 'Use';

  @override
  String get purchaseActivateLater => 'Not now';

  @override
  String get teamSubscription => 'Team subscription';

  @override
  String get teamSubscriptionUse => 'Let the team use your team subscription';

  @override
  String get unlock => 'Unlock';

  @override
  String cloudTrialDaysLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Your cloud sync trial ends in $count days',
      one: 'Your cloud sync trial ends in 1 day',
      zero: 'Your cloud sync trial ends today',
    );
    return '$_temp0';
  }

  @override
  String get cloudExpired =>
      'Your cloud sync has expired. Syncing is paused until you unlock it again.';

  @override
  String get buyCloud => 'Unlock cloud sync';

  @override
  String get cloudDescription =>
      'Unlocks syncing via the cloud server as well as Pro for all synced devices.';

  @override
  String get cloudActive =>
      'Cloud sync and Pro are unlocked on all synced devices. Thank you for your support!';

  @override
  String get cloudPaymentNotConfirmed =>
      'The purchase could not be confirmed by the server yet. Please try again later.';

  @override
  String get general => 'General';

  @override
  String get about => 'About';

  @override
  String get appVersion => 'Version';

  @override
  String get sourceCode => 'Source code';

  @override
  String get reportProblem => 'Report a problem';

  @override
  String get team => 'Team';

  @override
  String get teamDescription =>
      'Share projects with your team. Finish tasks and track your time together.';

  @override
  String get teamNeedsSync =>
      'Teams are shared via the sync server. Please enable sync first.';

  @override
  String get teamSetUpSync => 'Set up sync';

  @override
  String get teamUserName => 'Your name';

  @override
  String get teamUserNameDescription =>
      'Shown to the other members of your team';

  @override
  String get changeTeamUserName => 'Change your name';

  @override
  String get joinTeam => 'Join team';

  @override
  String get createTeam => 'Create team';

  @override
  String createTeamConfirmation(String name) {
    return 'Do you want to create the team \"$name\"?';
  }

  @override
  String get teamName => 'Team name';

  @override
  String get changeTeamName => 'Change team name';

  @override
  String get teamRequestPending => 'Waiting for approval';

  @override
  String teamRequestDate(String date) {
    return 'Requested on $date';
  }

  @override
  String get teamJoinCodeInstructions =>
      'Give this code to an admin of the team. They can add you in the team settings.';

  @override
  String get cancelTeamRequest => 'Cancel request';

  @override
  String get teamProjects => 'Team projects';

  @override
  String get teamSettings => 'Team settings';

  @override
  String get addTeamProject => 'Add team project';

  @override
  String get addTeamMember => 'Add team member';

  @override
  String get addTeamMemberDescription =>
      'Enter the code that is shown on the device of the new member';

  @override
  String addTeamMemberConfirmation(String userLabel) {
    return 'Do you want to add $userLabel to the team?';
  }

  @override
  String addTeamMemberSuccess(String userLabel) {
    return '$userLabel was added to the team';
  }

  @override
  String get teamMembers => 'Members';

  @override
  String teamMembersWithLimit(int count, int limit) {
    return 'Members ($count of $limit)';
  }

  @override
  String get teamFullTitle => 'Your team is full';

  @override
  String teamFullDescription(int limit) {
    return 'Your team subscription covers up to $limit members. Upgrade to a plan for teams of any size to add more.';
  }

  @override
  String get teamFullUpgrade => 'Upgrade';

  @override
  String get teamFull => 'Your team subscription does not allow more members';

  @override
  String teamPaymentTooManyMembers(int count, int limit) {
    return 'Your team has $count members, but this team subscription only covers $limit. It applies once enough members left the team.';
  }

  @override
  String teamMemberSelf(String userLabel) {
    return '$userLabel (you)';
  }

  @override
  String get teamPermissionAdmin => 'Admin';

  @override
  String get removeTeamMember => 'Remove from team';

  @override
  String removeTeamMemberConfirmation(String userLabel) {
    return 'Do you want to remove $userLabel from the team?';
  }

  @override
  String get remove => 'Remove';

  @override
  String get leaveTeam => 'Leave team';

  @override
  String get leaveTeamConfirmation =>
      'Do you want to leave the team? The team projects will be removed from your devices.';

  @override
  String get leaveTeamDeleteConfirmation =>
      'You are the last member of the team. If you leave, the team will be deleted with all its projects and entries.';

  @override
  String get leaveTeamLastAdmin =>
      'You are the last admin of the team. Make another member admin before you leave the team.';

  @override
  String get teamNoPermissionTitle => 'No permission';

  @override
  String get teamNoPermission =>
      'This entry belongs to another member of the team. You do not have the permission to change it.';

  @override
  String get teamNoPermissionRecording =>
      'This recording belongs to another member of the team. Only admins can change it.';

  @override
  String get alreadyInTeam => 'You are already part of a team';

  @override
  String get notInTeam => 'You are not part of a team';

  @override
  String get lastAdmin => 'The team needs at least one admin';

  @override
  String get pendingTeamRequest =>
      'Please cancel your pending team request first';

  @override
  String get userNotInTeam => 'The user is not part of the team';

  @override
  String get permissionInvalid => 'Unknown permission';

  @override
  String get labelInvalid => 'Please enter a name with at most 100 characters';

  @override
  String get errorNoEntryPermission =>
      'Some of your changes were reverted because you are not allowed to change these entries of your team';

  @override
  String get teamNoCreatePermission =>
      'You do not have the permission to add this to team projects.';

  @override
  String get changeTeamPermissions => 'Change permissions';

  @override
  String teamPermissionsOf(String userLabel) {
    return 'Permissions of $userLabel';
  }

  @override
  String get teamPermissionAdminDescription =>
      'Can manage the team and change everything';

  @override
  String get teamPermissionRead => 'See others\'';

  @override
  String get teamPermissionWriteOthers => 'Change others\'';

  @override
  String get teamPermissionCreate => 'Add new';

  @override
  String get teamPermissionsDescription =>
      'Members can always see and change their own entries. Team projects are visible to everyone. Recordings of others can only be changed by admins.';

  @override
  String get teamNoPermissions => 'Can only see team projects';

  @override
  String get teamRequestRefresh => 'Refresh';

  @override
  String get viewTeamMemberCalendar => 'View calendar';

  @override
  String get membersAndProjects => 'Members and projects';

  @override
  String get activeMembers => 'Active members';

  @override
  String get activeMembersDescription =>
      'Team members that tracked time in this period';

  @override
  String get timePerMember => 'Time per member';

  @override
  String get timePerMemberAndProject => 'Time per member and project';

  @override
  String get teamMember => 'Member';

  @override
  String get formerTeamMember => 'Former member';

  @override
  String get assignTask => 'Assign';

  @override
  String get assignTaskTitle => 'Assign task to';

  @override
  String get assignToMyself => 'Assign to myself';

  @override
  String get removeAssignment => 'Remove assignment';

  @override
  String get assignedTasksTitle => 'Tasks assigned to you';

  @override
  String get taskFilterSearch => 'Search tasks';

  @override
  String get taskFilterAll => 'All tasks';

  @override
  String get taskFilterOpen => 'Open';

  @override
  String get taskFilterCompleted => 'Completed';

  @override
  String get taskFilterAssignedTo => 'Assigned to';

  @override
  String get taskFilterAnyone => 'Anyone';

  @override
  String get taskOptions => 'More options';

  @override
  String get deleteTaskWithDescriptionConfirmation =>
      'The description of this task will be deleted as well. Are you sure?';

  @override
  String get doneTasksShown => 'All tasks are shown';

  @override
  String get doneTasksOfDayShown => 'Only done tasks of the day are shown';

  @override
  String get doneTasksHidden => 'Done tasks are hidden';

  @override
  String get removeDoneTasks => 'Remove all done tasks';

  @override
  String removeDoneTasksConfirmation(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count done tasks will be deleted, including hidden ones. Are you sure?',
      one: '1 done task will be deleted. Are you sure?',
    );
    return '$_temp0';
  }

  @override
  String get noMatchingTasks => 'No matching tasks';

  @override
  String get memberProjectFlow => 'Who works on what';

  @override
  String get memberProjectFlowDescription =>
      'Flow from team members to the projects they tracked time on';

  @override
  String get teamPlanDescription =>
      'All team timeblocks are the shared plan of the team and count as planned time for every member';

  @override
  String get planAdherencePerMember => 'Plan adherence per member';

  @override
  String get planAdherencePerMemberDescription =>
      'How much of the tracked time of each member lies within the team timeblocks of the same project';

  @override
  String get trackedAsPlanned => 'As planned';

  @override
  String get workingNow => 'Working right now';

  @override
  String get nobodyWorkingNow => 'Nobody is tracking time right now';

  @override
  String runningSince(String time) {
    return 'since $time';
  }

  @override
  String get homeWidgetNoTasks => 'No tasks';

  @override
  String get homeWidgetAgenda => 'Agenda';

  @override
  String get homeWidgetNoTimeblocks => 'No upcoming timeblocks';

  @override
  String get homeWidgetTomorrow => 'Tomorrow';

  @override
  String get homeWidgetAutomaticProject => 'Current project';

  @override
  String get homeWidgetAutomaticProjectDescription =>
      'The project of the running recording or of the current timeblock';

  @override
  String get welcomeTitle => 'Welcome to TimeSquirrel';

  @override
  String get welcomeText =>
      'Plan your time. Track what really happens. And see where your time really goes.';

  @override
  String get welcomeStartTitle => 'How are you starting?';

  @override
  String get welcomeStartNew => 'I\'m new to TimeSquirrel';

  @override
  String get welcomeStartNewDescription => 'Continue to read more';

  @override
  String get welcomeStartExisting => 'I already use it on another device';

  @override
  String get welcomeStartExistingDescription =>
      'Connect this device to sync your data';

  @override
  String get welcomeFirstStepsTitle => 'Your first steps';

  @override
  String get welcomePlanningTitle => 'The Planning tab';

  @override
  String get welcomePlanningText =>
      'Tap a free spot in the Planning tab. Create or select a project and choose a timeframe.';

  @override
  String get welcomeRecordingTitle => 'The Recording tab';

  @override
  String get welcomeRecordingText =>
      'Here you track what you actually do. Start and stop a recording with one button. Add and check off tasks.';

  @override
  String get welcomeTipsTitle => 'Good to know';

  @override
  String get welcomeBreaksTitle => 'Breaks';

  @override
  String get welcomeBreaksText =>
      'The app will automatically recognise two identical, consecutive recordings as one session with a break in between. You can also add breaks by editing a recording.';

  @override
  String get welcomeRecurringTitle => 'Changing recurring timeblocks';

  @override
  String get welcomeRecurringText =>
      'Changing the time of a recurring timeblock only affects future entries. Past days keep their plan, so your statistics stay accurate.';

  @override
  String get welcomeFreeTitle => 'Free to use';

  @override
  String welcomeFreeText(int days) {
    return 'TimeSquirrel is mostly free.\n\nOnly a few extras, such as task reminders and the floating notification, are part of Pro. You can try all of them for free during your first $days days.';
  }

  @override
  String get welcomeSupportTitle => 'Made with passion';

  @override
  String get welcomeSupportText =>
      'TimeSquirrel is open source and developed as a passion project. If it helps you, please consider supporting it. Every contribution keeps the project going.';

  @override
  String get welcomeSupportButton => 'Support TimeSquirrel';

  @override
  String get welcomeSourceCode => 'View the source code';

  @override
  String get welcomeNext => 'Next';

  @override
  String get welcomeBack => 'Back';

  @override
  String get welcomeSkip => 'Skip';

  @override
  String get welcomeGetStarted => 'Get started';

  @override
  String get shareProject => 'Share project';

  @override
  String shareProjectTitle(String projectName) {
    return 'Share $projectName';
  }

  @override
  String get shareProjectDescription =>
      'Anyone with a link can open the tasks of this project in the browser, without an account. Choose for each link what it allows.';

  @override
  String get shareTask => 'Share task';

  @override
  String shareTaskTitle(String taskTitle) {
    return 'Share $taskTitle';
  }

  @override
  String get shareTaskDescription =>
      'Anyone with a link can open this task in the browser, without an account. The link does not show the other tasks of the project. Choose for each link what it allows.';

  @override
  String get taskSaved => 'Task saved';

  @override
  String get sharedTask => 'Shared task';

  @override
  String get shareNeedsSync =>
      'Projects and tasks can only be shared once they are synced with a server.';

  @override
  String get createShareLink => 'Create link';

  @override
  String get shareLink => 'Link';

  @override
  String get deleteShareLink => 'Delete link';

  @override
  String get deleteShareLinkConfirmation =>
      'The link stops working for everyone who has it. This cannot be undone.';

  @override
  String get shareCanEditTask => 'Edit task';

  @override
  String get shareCanCreate => 'Add tasks';

  @override
  String get shareCanEdit => 'Edit tasks';

  @override
  String get shareCanDelete => 'Delete tasks';

  @override
  String get shareNeverExpires => 'Never expires';

  @override
  String shareExpiresOn(String date) {
    return 'Expires after $date';
  }

  @override
  String shareExpiredOn(String date) {
    return 'Expired after $date';
  }

  @override
  String get shareExpiry => 'Expiry date';

  @override
  String get shareRemoveExpiry => 'Remove expiry date';

  @override
  String get shareNoEditPermission =>
      'This link does not allow changing tasks.';

  @override
  String get shareNoCreatePermission =>
      'This link does not allow adding tasks.';

  @override
  String get shareChangesNotSaved =>
      'Your changes could not be saved. Check your connection.';

  @override
  String get shareChangeRefused =>
      'Some of your changes were reverted because this link does not allow them.';

  @override
  String get shareCouldNotLoad =>
      'The link could not be opened. Check your connection.';

  @override
  String get reload => 'Reload';

  @override
  String get shareNotFound => 'This link does not exist (anymore).';

  @override
  String get shareExpired => 'This link has expired.';

  @override
  String get projectNotFound =>
      'The project could not be found on the server. Please sync it first.';

  @override
  String get taskNotFound =>
      'The task could not be found on the server. Please sync it first.';

  @override
  String get invalidShare => 'The link could not be saved.';

  @override
  String get invalidTask => 'The task could not be saved.';

  @override
  String get breaks => 'Breaks';

  @override
  String get addBreak => 'Add break';

  @override
  String get deleteBreak => 'Delete break';

  @override
  String get noBreaks => 'No breaks';

  @override
  String get breakMustBeWithinRecording =>
      'Breaks must lie between the start and the end of the recording.';

  @override
  String get breakMustNotBeInFuture => 'Breaks must not end in the future.';

  @override
  String get autoBreak => 'Automatic break';

  @override
  String get autoBreakExplanation =>
      'When a recording exceeds the time, a break is added where the time was reached (unless it already has enough breaks).';

  @override
  String get autoBreakAfterHours => 'After';

  @override
  String get autoBreakDurationMinutes => 'Break';

  @override
  String get inHours => 'in hours';

  @override
  String get inMinutes => 'in minutes';

  @override
  String get invalidPositiveNumber => 'Enter a number greater than 0';
}
