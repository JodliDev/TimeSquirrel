import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen_l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'TimeSquirrel'**
  String get appTitle;

  /// Error message when user creation fails
  ///
  /// In en, this message translates to:
  /// **'Failed to create user'**
  String get failedToCreateUser;

  /// Error message when userId or token is missing
  ///
  /// In en, this message translates to:
  /// **'userId and token are required'**
  String get userIdAndTokenRequired;

  /// Fallback error message
  ///
  /// In en, this message translates to:
  /// **'Unknown error'**
  String get unknownError;

  /// Home navigation label
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// Calendar navigation and title label
  ///
  /// In en, this message translates to:
  /// **'Calendar'**
  String get calendar;

  /// Tooltip of the button that collapses the recording controls on the home screen
  ///
  /// In en, this message translates to:
  /// **'Hide recording controls'**
  String get hideRecordingControls;

  /// Tooltip of the button that expands the collapsed recording controls on the home screen
  ///
  /// In en, this message translates to:
  /// **'Show recording controls'**
  String get showRecordingControls;

  /// Tooltip of the button that shows the previous day, week or month in the calendar
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get previousPage;

  /// Tooltip of the button that shows the next day, week or month in the calendar
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get nextPage;

  /// Tab label of the home screen showing the planned timeblocks
  ///
  /// In en, this message translates to:
  /// **'Planning'**
  String get planning;

  /// Tab label of the home screen showing the recordings on top of the planned timeblocks
  ///
  /// In en, this message translates to:
  /// **'Recording'**
  String get recording;

  /// Tab label of the calendar showing the planned timeblocks
  ///
  /// In en, this message translates to:
  /// **'Timeblocks'**
  String get timeblocks;

  /// Tab label of the calendar showing the recordings on top of the planned timeblocks
  ///
  /// In en, this message translates to:
  /// **'Recordings'**
  String get recordings;

  /// Logout button label
  ///
  /// In en, this message translates to:
  /// **'Logout'**
  String get logout;

  /// Username field label
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get username;

  /// Password field label
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// Form validation required message
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get requiredText;

  /// Link to register screen
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? Register'**
  String get dontHaveAnAccountRegister;

  /// Backup tooltip
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backup;

  /// Database backup dialog title
  ///
  /// In en, this message translates to:
  /// **'Database backup'**
  String get databaseBackup;

  /// Database backup dialog description
  ///
  /// In en, this message translates to:
  /// **'Here, you can save the database to a file or restore a created backup.'**
  String get databaseBackupDescription;

  /// Save button label
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Restore button label
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restore;

  /// Cancel button label
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Delete button label
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// Add button label
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// Jump to today tooltip
  ///
  /// In en, this message translates to:
  /// **'Jump to Today'**
  String get jumpToToday;

  /// Calendar day format label
  ///
  /// In en, this message translates to:
  /// **'Day'**
  String get day;

  /// Calendar week format label
  ///
  /// In en, this message translates to:
  /// **'Week'**
  String get week;

  /// Calendar 2 weeks format label
  ///
  /// In en, this message translates to:
  /// **'2 Weeks'**
  String get twoWeeks;

  /// Calendar month format label
  ///
  /// In en, this message translates to:
  /// **'Month'**
  String get month;

  /// Count of timeblocks for a day
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 timeblock} other{{count} timeblocks}}'**
  String timeblocksCount(num count);

  /// Error message with error detail
  ///
  /// In en, this message translates to:
  /// **'Error: {error}'**
  String errorPrefix(String error);

  /// Add timeblock action / title
  ///
  /// In en, this message translates to:
  /// **'Add Timeblock'**
  String get addTimeblock;

  /// Edit timeblock title
  ///
  /// In en, this message translates to:
  /// **'Edit Timeblock'**
  String get editTimeblock;

  /// Message when timeblock is moved
  ///
  /// In en, this message translates to:
  /// **'Moved \"{title}\" to {date} at {time}'**
  String movedTimeblock(String title, String date, String time);

  /// Validation message when end time is before start time
  ///
  /// In en, this message translates to:
  /// **'End time must be after starting time.'**
  String get endTimeMustBeAfterStartTime;

  /// Default timeblock title
  ///
  /// In en, this message translates to:
  /// **'Timeblock'**
  String get timeblock;

  /// Delete timeblock dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete Timeblock'**
  String get deleteTimeblock;

  /// Confirmation message when deleting a timeblock
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this timeblock?'**
  String get deleteTimeblockConfirmation;

  /// Title input hint
  ///
  /// In en, this message translates to:
  /// **'e.g. Team Standup, Focus Time'**
  String get titleHint;

  /// Validation message when title is missing
  ///
  /// In en, this message translates to:
  /// **'Please enter a title'**
  String get pleaseEnterTitle;

  /// Date label
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get date;

  /// Start time label
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get start;

  /// End time label
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get end;

  /// Recurrence label
  ///
  /// In en, this message translates to:
  /// **'Recurrence'**
  String get recurrence;

  /// Recurrence option: does not repeat
  ///
  /// In en, this message translates to:
  /// **'Does not repeat'**
  String get doesNotRepeat;

  /// Recurrence option: repeats daily
  ///
  /// In en, this message translates to:
  /// **'Repeats Daily'**
  String get repeatsDaily;

  /// Recurrence option: repeats weekly
  ///
  /// In en, this message translates to:
  /// **'Repeats Weekly'**
  String get repeatsWeekly;

  /// Recurrence option: repeats monthly on the same day of the month
  ///
  /// In en, this message translates to:
  /// **'Repeats Monthly'**
  String get repeatsMonthly;

  /// Chip with the weekdays a weekly timeblock occurs on, e.g. Repeats on Mon, Wed
  ///
  /// In en, this message translates to:
  /// **'Repeats on {days}'**
  String repeatsOn(String days);

  /// Label for the last day a recurring timeblock occurs on
  ///
  /// In en, this message translates to:
  /// **'End Recurrence'**
  String get endRecurrence;

  /// Shown when a recurring timeblock recurs indefinitely
  ///
  /// In en, this message translates to:
  /// **'No end date'**
  String get noEndDate;

  /// Label of the switch that shows a reminder when a timeblock starts
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get timeblockReminder;

  /// Subtitle of the reminder switch in the timeblock dialog
  ///
  /// In en, this message translates to:
  /// **'Shows a notification when this timeblock starts'**
  String get timeblockReminderDescription;

  /// Name of the Android notification channel of the reminders of timeblocks
  ///
  /// In en, this message translates to:
  /// **'Timeblock reminders'**
  String get timeblockRemindersChannel;

  /// Description of the Android notification channel of the reminders of timeblocks
  ///
  /// In en, this message translates to:
  /// **'Reminds you when a timeblock starts'**
  String get timeblockRemindersChannelDescription;

  /// Tooltip of the button that starts a recording
  ///
  /// In en, this message translates to:
  /// **'Start recording'**
  String get startRecording;

  /// Tooltip of the button that stops a recording
  ///
  /// In en, this message translates to:
  /// **'Stop recording'**
  String get stopRecording;

  /// Name of the Android notification channel of the floating notification
  ///
  /// In en, this message translates to:
  /// **'Current project'**
  String get floatingNotificationChannel;

  /// Description of the Android notification channel of the floating notification
  ///
  /// In en, this message translates to:
  /// **'Shows the current project and the running time'**
  String get floatingNotificationChannelDescription;

  /// Setting (desktop only): closing the main window keeps the app running in the tray
  ///
  /// In en, this message translates to:
  /// **'Close into tray'**
  String get closeToTray;

  /// Description of the closeToTray setting
  ///
  /// In en, this message translates to:
  /// **'Keep TimeSquirrel running in the tray when the main window is closed'**
  String get closeToTrayDescription;

  /// Setting: no floating window (desktop) or floating notification (mobile) is shown
  ///
  /// In en, this message translates to:
  /// **'Hide floating notification'**
  String get hideFloatingNotification;

  /// Description of the hideFloatingNotification setting
  ///
  /// In en, this message translates to:
  /// **'Otherwise, it shows the active timeblock or the running recording, with a button to start or stop recording'**
  String get hideFloatingNotificationDescription;

  /// Title of the dialog that is shown once when the trial of the Pro features ended
  ///
  /// In en, this message translates to:
  /// **'Thanks for trying Pro!'**
  String get trialEndedTitle;

  /// Text of the dialog that is shown once when the trial of the Pro features ended
  ///
  /// In en, this message translates to:
  /// **'Most of TimeSquirrel is free, so you will probably not miss anything.\n\nBut if you can afford it, please consider supporting this open source project.'**
  String get trialEndedText;

  /// Button of the trial ended dialog that closes it
  ///
  /// In en, this message translates to:
  /// **'Thank you!'**
  String get trialEndedDismiss;

  /// Button of the trial ended dialog that opens the shop
  ///
  /// In en, this message translates to:
  /// **'Support TimeSquirrel'**
  String get trialEndedSupport;

  /// Shown in the floating window (desktop) while the main window is in the tray and neither a timeblock nor a recording is active
  ///
  /// In en, this message translates to:
  /// **'No active timeblock'**
  String get noActiveTimeblock;

  /// Item of the tray icon menu that shows the main window
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get trayOpen;

  /// Item of the tray icon menu that closes the app
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get trayClose;

  /// Title of the settings card with window related settings (desktop only)
  ///
  /// In en, this message translates to:
  /// **'Window'**
  String get windowSettings;

  /// Shown in the iOS floating notification while recording (iOS notifications can not show a running time)
  ///
  /// In en, this message translates to:
  /// **'Recording since {time}'**
  String recordingSince(String time);

  /// Error when the end recurrence date is before the timeblock date
  ///
  /// In en, this message translates to:
  /// **'End recurrence must not be before the start date'**
  String get endRecurrenceBeforeDate;

  /// Color label
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get color;

  /// Projects navigation and title label
  ///
  /// In en, this message translates to:
  /// **'Projects'**
  String get projects;

  /// Project label
  ///
  /// In en, this message translates to:
  /// **'Project'**
  String get project;

  /// Add project dialog title / button label
  ///
  /// In en, this message translates to:
  /// **'Add Project'**
  String get addProject;

  /// Edit project dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit Project'**
  String get editProject;

  /// Delete project dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete Project'**
  String get deleteProject;

  /// Confirmation message when deleting a project
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this project?'**
  String get deleteProjectConfirmation;

  /// Project name input label
  ///
  /// In en, this message translates to:
  /// **'Project Name'**
  String get projectName;

  /// Label for the payment type new recordings of a project start with
  ///
  /// In en, this message translates to:
  /// **'Default payment'**
  String get defaultPaymentType;

  /// Payment type: the work is not paid
  ///
  /// In en, this message translates to:
  /// **'No payment'**
  String get paymentTypeNone;

  /// Payment type: the work is paid per hour
  ///
  /// In en, this message translates to:
  /// **'Hourly'**
  String get paymentTypeHourly;

  /// Payment type: the work is paid per task
  ///
  /// In en, this message translates to:
  /// **'Per task'**
  String get paymentTypePerTask;

  /// Label of the payment input when the payment type is hourly
  ///
  /// In en, this message translates to:
  /// **'Hourly rate'**
  String get hourlyRate;

  /// Label of the payment input when the payment type is per task
  ///
  /// In en, this message translates to:
  /// **'Payment per task'**
  String get paymentPerTask;

  /// Tooltip of the button that cycles through the payment types of a recording
  ///
  /// In en, this message translates to:
  /// **'Payment: {type}'**
  String changePaymentType(String type);

  /// Project name input hint
  ///
  /// In en, this message translates to:
  /// **'e.g. Work, Personal, Study'**
  String get projectNameHint;

  /// Validation message when project name is missing
  ///
  /// In en, this message translates to:
  /// **'Please enter a project name'**
  String get pleaseEnterProjectName;

  /// Widget label when no project is active
  ///
  /// In en, this message translates to:
  /// **'Nothing active'**
  String get nothingActive;

  /// Dropdown label to select project
  ///
  /// In en, this message translates to:
  /// **'Select Project'**
  String get selectProject;

  /// Validation message when project is not selected
  ///
  /// In en, this message translates to:
  /// **'Please select a project'**
  String get pleaseSelectProject;

  /// Dropdown option to add a new project
  ///
  /// In en, this message translates to:
  /// **'Add new project...'**
  String get addNewProject;

  /// Button label to show additional options
  ///
  /// In en, this message translates to:
  /// **'Additional Options'**
  String get additionalOptions;

  /// No description provided for @timeblockDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get timeblockDescription;

  /// Empty state message when no projects exist
  ///
  /// In en, this message translates to:
  /// **'No projects yet'**
  String get noProjectsYet;

  /// Settings navigation and title label
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// Server URL field label
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get serverUrl;

  /// Server sync section label
  ///
  /// In en, this message translates to:
  /// **'Server Sync'**
  String get serverSync;

  /// Switch label to enable server sync
  ///
  /// In en, this message translates to:
  /// **'Enable server sync'**
  String get enableServerSync;

  /// Button to trigger immediate sync
  ///
  /// In en, this message translates to:
  /// **'Sync Now'**
  String get syncNow;

  /// Message when sync fails
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get syncFailed;

  /// Label displaying last sync timestamp
  ///
  /// In en, this message translates to:
  /// **'Last sync: {time}'**
  String lastSync(String time);

  /// Label when sync has never occurred
  ///
  /// In en, this message translates to:
  /// **'Never'**
  String get never;

  /// Account section label
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// Error message when sync is called while already in progress
  ///
  /// In en, this message translates to:
  /// **'Sync already in progress'**
  String get syncInProgress;

  /// Title of the sync settings card
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get sync;

  /// Sync status when sync is not set up or disabled
  ///
  /// In en, this message translates to:
  /// **'Sync not enabled'**
  String get syncNotEnabled;

  /// Sync status and option for syncing with the cloud server
  ///
  /// In en, this message translates to:
  /// **'Cloud sync'**
  String get cloudSync;

  /// Sync status when syncing with a self hosted server
  ///
  /// In en, this message translates to:
  /// **'Server sync ({url})'**
  String serverSyncWithUrl(String url);

  /// Button and title of the screen to set up sync
  ///
  /// In en, this message translates to:
  /// **'Set up sync'**
  String get setUpSync;

  /// Option for syncing with a self hosted server
  ///
  /// In en, this message translates to:
  /// **'Self hosted'**
  String get selfHosted;

  /// Label of the domain name field of a self hosted server
  ///
  /// In en, this message translates to:
  /// **'Domain name'**
  String get domainName;

  /// Button to join the sync of another device
  ///
  /// In en, this message translates to:
  /// **'Join existing'**
  String get joinExisting;

  /// Description of the join existing button
  ///
  /// In en, this message translates to:
  /// **'Use the synced data of one of your other devices'**
  String get joinExistingDescription;

  /// Button to create a new sync account
  ///
  /// In en, this message translates to:
  /// **'Create new'**
  String get createNew;

  /// Description of the create new button
  ///
  /// In en, this message translates to:
  /// **'Start syncing the data of this device'**
  String get createNewDescription;

  /// Confirmation message before creating a new sync account
  ///
  /// In en, this message translates to:
  /// **'Do you want to create a new sync account? The data of this device will then be synced with the server.'**
  String get createNewConfirmation;

  /// Title of the dialog that is shown after sync was set up successfully
  ///
  /// In en, this message translates to:
  /// **'Sync is set up'**
  String get syncSetUpSuccessTitle;

  /// Explains in the dialog after setting up sync how to connect more devices
  ///
  /// In en, this message translates to:
  /// **'Connect other devices via: Settings > Set up sync > Add device.'**
  String get syncSetUpSuccessDevices;

  /// Explains in the dialog after setting up sync why and where to add an email address
  ///
  /// In en, this message translates to:
  /// **'You can add an email address for recovery in: Settings > Set up sync.'**
  String get syncSetUpSuccessEmail;

  /// Explains in the dialog after setting up sync where to connect calendar apps
  ///
  /// In en, this message translates to:
  /// **'Connect calendars via CalDAV in: Settings > Set up sync.'**
  String get syncSetUpSuccessCalendars;

  /// Explains in the dialog after setting up sync that teams and sharing are available now
  ///
  /// In en, this message translates to:
  /// **'You can now set up teams and share projects with others.'**
  String get syncSetUpSuccessTeams;

  /// Note in the dialog after setting up sync with the cloud server that it has to be paid after the trial
  ///
  /// In en, this message translates to:
  /// **'Please note: Cloud sync is only free for the first two weeks.'**
  String get syncSetUpSuccessCloudTrial;

  /// Instructions shown together with the join code
  ///
  /// In en, this message translates to:
  /// **'Enter this code on another device via Settings > Sync > Set up sync > Add device'**
  String get joinCodeInstructions;

  /// Shown while waiting for another device to confirm the join code
  ///
  /// In en, this message translates to:
  /// **'Waiting for confirmation…'**
  String get waitingForConfirmation;

  /// Title of the settings card and button for adding another device
  ///
  /// In en, this message translates to:
  /// **'Add device'**
  String get addDevice;

  /// Description of the add device settings card
  ///
  /// In en, this message translates to:
  /// **'Give another device access to your synced data. Select \"Join existing\" on the other device to get a code.'**
  String get addDeviceDescription;

  /// Explains in the dialog for adding a device how to get the code on the other device when using cloud sync
  ///
  /// In en, this message translates to:
  /// **'On your other device, get its code via:\nSettings > Set up sync > Join existing > Via another device'**
  String get addDeviceInstructions;

  /// Label of the join code field
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get joinCode;

  /// Snackbar message when a device was added
  ///
  /// In en, this message translates to:
  /// **'Device was added'**
  String get addDeviceSuccess;

  /// Server error message for unknown join codes
  ///
  /// In en, this message translates to:
  /// **'The code is invalid, expired or was already used. If you did not enter it yourself before, deny the request on the new device.'**
  String get joinCodeInvalid;

  /// Server error message when a join request expired
  ///
  /// In en, this message translates to:
  /// **'The request expired. Please try again'**
  String get joinCodeExpired;

  /// Server error message when a rate limit was reached
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Please try again later'**
  String get tooManyRequests;

  /// Server error message when accepting a join request that was not approved
  ///
  /// In en, this message translates to:
  /// **'The request was not approved yet'**
  String get joinRequestNotApproved;

  /// Asks the existing device to confirm the device that wants to join
  ///
  /// In en, this message translates to:
  /// **'Do you want to give \"{name}\" access to your synced data?'**
  String addDeviceConfirmation(String name);

  /// Title of the dialog confirming the device that approved the join request
  ///
  /// In en, this message translates to:
  /// **'Join sync'**
  String get joinSync;

  /// Asks the new device to confirm the device that approved the join request
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" approved your request. Do you want to use its synced data? Only continue if this is your device.'**
  String joinConfirmation(String name);

  /// Button to allow a request
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get allow;

  /// Button to deny a request
  ///
  /// In en, this message translates to:
  /// **'Deny'**
  String get deny;

  /// Button and dialog title for removing the sync connection of this device
  ///
  /// In en, this message translates to:
  /// **'Disconnect current sync'**
  String get disconnectSync;

  /// Warning in the dialog that confirms disconnecting the sync
  ///
  /// In en, this message translates to:
  /// **'No data is deleted from the server or from this device. But if this is your last connected device and you did not provide an email address, you might lose access to your sync account permanently.'**
  String get disconnectSyncConfirmation;

  /// Button confirming to disconnect the sync
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get disconnect;

  /// Snackbar message when the sync was disconnected
  ///
  /// In en, this message translates to:
  /// **'Sync was disconnected'**
  String get syncDisconnected;

  /// Snackbar message when the sync was disconnected but the session could not be deleted on the server
  ///
  /// In en, this message translates to:
  /// **'Sync was disconnected, but the server could not be reached. Remove this device via \"Connected devices\" on another device.'**
  String get syncDisconnectedSessionNotDeleted;

  /// Title of the settings card listing the devices connected to the sync
  ///
  /// In en, this message translates to:
  /// **'Connected devices'**
  String get connectedDevices;

  /// Description of the connected devices settings card
  ///
  /// In en, this message translates to:
  /// **'Devices that have access to your synced data. Remove devices that you do not use anymore or that were lost.'**
  String get connectedDevicesDescription;

  /// Marks the current device in the list of connected devices
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get thisDevice;

  /// Name of a connected device without a name
  ///
  /// In en, this message translates to:
  /// **'Unknown device'**
  String get unknownDevice;

  /// Button and dialog title for removing the sync access of another device
  ///
  /// In en, this message translates to:
  /// **'Remove device'**
  String get removeDevice;

  /// Confirmation for removing the sync access of another device
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will not be able to sync anymore. Its local data is not deleted. Are you sure?'**
  String removeDeviceConfirmation(String name);

  /// Label of the optional email address field of the sync account
  ///
  /// In en, this message translates to:
  /// **'Email address (optional)'**
  String get syncEmail;

  /// Explains what the optional email address of the sync account is used for
  ///
  /// In en, this message translates to:
  /// **'Only used to restore your account or to inform you about security breaches.'**
  String get syncEmailDescription;

  /// Snackbar message when the email address was saved
  ///
  /// In en, this message translates to:
  /// **'Email address was saved'**
  String get syncEmailSaved;

  /// Server error message for invalid email addresses
  ///
  /// In en, this message translates to:
  /// **'The email address is invalid'**
  String get emailInvalid;

  /// Server error message when the email address belongs to another account
  ///
  /// In en, this message translates to:
  /// **'This email address is already used by another account'**
  String get emailAlreadyExists;

  /// Label of the text field for the name of this device when setting up sync
  ///
  /// In en, this message translates to:
  /// **'Device name'**
  String get deviceName;

  /// Explains in the text field for the device name what it is used for
  ///
  /// In en, this message translates to:
  /// **'Helps you to recognize this device easily'**
  String get deviceNameDescription;

  /// Title of the dialog for choosing how to join an existing sync
  ///
  /// In en, this message translates to:
  /// **'How do you want to connect?'**
  String get joinMethod;

  /// Option to join an existing sync by confirming a code on another device
  ///
  /// In en, this message translates to:
  /// **'Via another device'**
  String get joinViaDevice;

  /// Description of the option to join via another device
  ///
  /// In en, this message translates to:
  /// **'Confirm a code on one of your connected devices'**
  String get joinViaDeviceDescription;

  /// Option to join an existing sync by receiving a code via email
  ///
  /// In en, this message translates to:
  /// **'Via email'**
  String get joinViaEmail;

  /// Description of the option to join via email
  ///
  /// In en, this message translates to:
  /// **'Receive a code at the email address of your sync account'**
  String get joinViaEmailDescription;

  /// Label of an email address field
  ///
  /// In en, this message translates to:
  /// **'Email address'**
  String get email;

  /// Button to send a join code to an email address
  ///
  /// In en, this message translates to:
  /// **'Send code'**
  String get sendCode;

  /// Asks for the join code that was sent via email
  ///
  /// In en, this message translates to:
  /// **'Enter the code that was just sent to {email}.'**
  String joinEmailCodeInstructions(String email);

  /// Button to connect to an existing sync
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// Server error message when no user has the email address
  ///
  /// In en, this message translates to:
  /// **'No sync account uses this email address'**
  String get emailUnknown;

  /// Server error message when sending an email failed
  ///
  /// In en, this message translates to:
  /// **'The email could not be sent. Please try again later'**
  String get emailSendFailed;

  /// Server error message when the join code sent via email was entered wrong
  ///
  /// In en, this message translates to:
  /// **'The code is wrong'**
  String get joinCodeWrong;

  /// Title of dialog asking whether to edit one or all recurring occurrences
  ///
  /// In en, this message translates to:
  /// **'Edit Recurring Timeblock'**
  String get editRecurringTimeblock;

  /// Question asking whether to edit one or all recurring occurrences
  ///
  /// In en, this message translates to:
  /// **'Do you want to edit all occurrences or only the one for this specific day?'**
  String get editRecurringQuestion;

  /// Option to edit all recurring occurrences
  ///
  /// In en, this message translates to:
  /// **'All occurrences'**
  String get allOccurrences;

  /// Option to edit only this day's occurrence
  ///
  /// In en, this message translates to:
  /// **'Only this day'**
  String get onlyThisDay;

  /// Error when an exception of a recurring timeblock is dragged to another day in the calendar
  ///
  /// In en, this message translates to:
  /// **'Exceptions of recurring timeblocks can only be moved within their day.'**
  String get exceptionCannotChangeDay;

  /// Notice stating that saving will create an exception for this day
  ///
  /// In en, this message translates to:
  /// **'This will add an exception for {date}'**
  String addingExceptionForThisDay(String date);

  /// Add Task entry action / dialog title
  ///
  /// In en, this message translates to:
  /// **'Add Task'**
  String get addTask;

  /// Edit Task entry dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit Task'**
  String get editTask;

  /// Delete task confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete Task'**
  String get deleteTask;

  /// Confirmation message when deleting a task
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this task?'**
  String get deleteTaskConfirmation;

  /// Task entry title input label
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get taskTitle;

  /// Task entry description input label
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get taskDescription;

  /// Helper text below the description field of the task dialog
  ///
  /// In en, this message translates to:
  /// **'Supports Markdown'**
  String get taskDescriptionMarkdownHint;

  /// Helper text below the rendered (Markdown) description of the task dialog
  ///
  /// In en, this message translates to:
  /// **'Double tap to edit'**
  String get taskDescriptionDoubleTapToEdit;

  /// Shown in the preview of an empty task description
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get noTaskDescription;

  /// Segment of the task dialog that shows the description as text to edit
  ///
  /// In en, this message translates to:
  /// **'Write'**
  String get markdownWrite;

  /// Tooltip of the Markdown toolbar button that formats the text as: Bold
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get markdownBold;

  /// Tooltip of the Markdown toolbar button that formats the text as: Italic
  ///
  /// In en, this message translates to:
  /// **'Italic'**
  String get markdownItalic;

  /// Tooltip of the Markdown toolbar button that formats the text as: Heading
  ///
  /// In en, this message translates to:
  /// **'Heading'**
  String get markdownHeading;

  /// Tooltip of the Markdown toolbar button that formats the text as: Bulleted list
  ///
  /// In en, this message translates to:
  /// **'Bulleted list'**
  String get markdownBulletList;

  /// Tooltip of the Markdown toolbar button that formats the text as: Numbered list
  ///
  /// In en, this message translates to:
  /// **'Numbered list'**
  String get markdownNumberedList;

  /// Tooltip of the Markdown toolbar button that formats the text as: Checklist
  ///
  /// In en, this message translates to:
  /// **'Checklist'**
  String get markdownChecklist;

  /// Tooltip of the Markdown toolbar button that formats the text as: Link
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get markdownLink;

  /// Tooltip of the Markdown toolbar button that formats the text as: Code
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get markdownCode;

  /// Tooltip of the Markdown toolbar button that formats the text as: Quote
  ///
  /// In en, this message translates to:
  /// **'Quote'**
  String get markdownQuote;

  /// Segment of the task dialog that shows the description rendered as Markdown
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get markdownPreview;

  /// Label for the first day a Task entry is shown on
  ///
  /// In en, this message translates to:
  /// **'Begin date'**
  String get taskBeginDate;

  /// Tooltip of the button that removes the begin date of a Task entry
  ///
  /// In en, this message translates to:
  /// **'Remove begin date'**
  String get clearTaskBeginDate;

  /// Label for the last day a Task entry should be done on
  ///
  /// In en, this message translates to:
  /// **'Due date'**
  String get taskDueDate;

  /// Tooltip of the button that removes the due date of a Task entry
  ///
  /// In en, this message translates to:
  /// **'Remove due date'**
  String get clearTaskDueDate;

  /// Shown below a Task entry that has a due date
  ///
  /// In en, this message translates to:
  /// **'Due {date}'**
  String taskDueOn(String date);

  /// Shown below an open Task entry whose due date has passed
  ///
  /// In en, this message translates to:
  /// **'Was due {date}'**
  String taskOverdue(String date);

  /// Label for the time a notification reminds of a Task entry
  ///
  /// In en, this message translates to:
  /// **'Reminder'**
  String get taskReminder;

  /// Tooltip of the button that removes the reminder of a Task entry
  ///
  /// In en, this message translates to:
  /// **'Remove reminder'**
  String get clearTaskReminder;

  /// Button of a reminder notification that marks the Task entry as done
  ///
  /// In en, this message translates to:
  /// **'Mark as done'**
  String get markTaskDone;

  /// Name of the Android notification channel of the reminders of Task entries
  ///
  /// In en, this message translates to:
  /// **'Task reminders'**
  String get taskRemindersChannel;

  /// Description of the Android notification channel of the reminders of Task entries
  ///
  /// In en, this message translates to:
  /// **'Reminds you of tasks at the time you set'**
  String get taskRemindersChannelDescription;

  /// iOS notification shown after the last notification that could be scheduled (iOS limits how many notifications an app can schedule)
  ///
  /// In en, this message translates to:
  /// **'Open TimeSquirrel so your upcoming reminders and timeblock notifications stay scheduled'**
  String get openAppToScheduleNotifications;

  /// Shown below a Task entry that has not begun yet
  ///
  /// In en, this message translates to:
  /// **'Begins {date}'**
  String taskBeginsOn(String date);

  /// Label of the priority selection of a Task entry
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get taskPriority;

  /// Chip of the task dialog that shows the selected priority, e.g. 'High priority'
  ///
  /// In en, this message translates to:
  /// **'{level} priority'**
  String taskPriorityLevel(String level);

  /// Priority of a Task entry: no priority
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get taskPriorityNone;

  /// Priority of a Task entry: low
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get taskPriorityLow;

  /// Priority of a Task entry: medium
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get taskPriorityMedium;

  /// Priority of a Task entry: high
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get taskPriorityHigh;

  /// Label of the input for adding tags to a Task entry
  ///
  /// In en, this message translates to:
  /// **'Tags'**
  String get taskTags;

  /// Hint of the input for adding tags to a Task entry
  ///
  /// In en, this message translates to:
  /// **'Type a tag and press Enter'**
  String get addTaskTagHint;

  /// Tooltip of the button that removes a tag from a Task entry
  ///
  /// In en, this message translates to:
  /// **'Remove tag'**
  String get removeTaskTag;

  /// Statistics navigation and title label
  ///
  /// In en, this message translates to:
  /// **'Statistics'**
  String get statistics;

  /// Statistics tab showing an overview of the tracked time
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get overview;

  /// Statistics tab comparing planned and tracked time
  ///
  /// In en, this message translates to:
  /// **'Plan vs. Actual'**
  String get planVsActual;

  /// Title of the table showing the tracked time per project and day, week or month
  ///
  /// In en, this message translates to:
  /// **'Timesheet'**
  String get timesheet;

  /// Statistics year period label
  ///
  /// In en, this message translates to:
  /// **'Year'**
  String get year;

  /// Statistics custom period label
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// Project filter option to include all projects
  ///
  /// In en, this message translates to:
  /// **'All projects'**
  String get allProjects;

  /// Label for recorded time
  ///
  /// In en, this message translates to:
  /// **'Tracked'**
  String get tracked;

  /// Label for time planned in timeblocks
  ///
  /// In en, this message translates to:
  /// **'Planned'**
  String get planned;

  /// Label for recorded time when compared to planned time
  ///
  /// In en, this message translates to:
  /// **'Actual'**
  String get actual;

  /// Label for the difference between tracked and planned time
  ///
  /// In en, this message translates to:
  /// **'Difference'**
  String get difference;

  /// Label for a total sum
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get total;

  /// Label for the current day
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// Title of the chart showing the tracked time per project
  ///
  /// In en, this message translates to:
  /// **'Time per project'**
  String get timePerProject;

  /// Title of the chart showing the tracked time over time
  ///
  /// In en, this message translates to:
  /// **'Tracked time'**
  String get trackedTime;

  /// Title of the heatmap showing the tracked time per day
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get activity;

  /// Average tracked time of the days with tracked time
  ///
  /// In en, this message translates to:
  /// **'Average per day'**
  String get averagePerDay;

  /// Average duration of a recording
  ///
  /// In en, this message translates to:
  /// **'Average session'**
  String get averageSession;

  /// Longest duration of a recording
  ///
  /// In en, this message translates to:
  /// **'Longest session'**
  String get longestSession;

  /// Share of planned time spent on the planned project
  ///
  /// In en, this message translates to:
  /// **'Plan adherence'**
  String get planAdherence;

  /// Description of the plan adherence
  ///
  /// In en, this message translates to:
  /// **'Planned time spent on the planned project'**
  String get planAdherenceDescription;

  /// Share of tracked time outside of any timeblock
  ///
  /// In en, this message translates to:
  /// **'Unplanned time'**
  String get unplannedTime;

  /// Description of the unplanned time
  ///
  /// In en, this message translates to:
  /// **'Tracked time outside of any timeblock'**
  String get unplannedTimeDescription;

  /// Title of the chart comparing planned and tracked time per project
  ///
  /// In en, this message translates to:
  /// **'Planned vs. actual per project'**
  String get plannedVsActualPerProject;

  /// Title of the chart comparing planned and tracked time over time
  ///
  /// In en, this message translates to:
  /// **'Planned vs. actual over time'**
  String get plannedVsActualOverTime;

  /// Timesheets navigation and title label
  ///
  /// In en, this message translates to:
  /// **'Timesheets'**
  String get timesheets;

  /// Timesheets tab showing the tracked hours per project
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hours;

  /// Timesheets tab showing the earnings per project
  ///
  /// In en, this message translates to:
  /// **'Earnings'**
  String get earnings;

  /// Timesheets tab listing every recording
  ///
  /// In en, this message translates to:
  /// **'Entries'**
  String get entries;

  /// Timesheets tab showing the effective hourly rate per project
  ///
  /// In en, this message translates to:
  /// **'Rates'**
  String get rates;

  /// Title of the table showing the earnings per project and day, week or month
  ///
  /// In en, this message translates to:
  /// **'Earnings per project'**
  String get earningsPerProject;

  /// Title of the table showing the effective hourly rate per project
  ///
  /// In en, this message translates to:
  /// **'Effective rate per project'**
  String get effectiveRatePerProject;

  /// Subtitle of the table showing the effective hourly rate per project
  ///
  /// In en, this message translates to:
  /// **'Hourly and per-task rates are based on the tracked time of that kind of work'**
  String get effectiveRatePerProjectDescription;

  /// Label of the dropdown selecting to which step the durations on the timesheets are rounded
  ///
  /// In en, this message translates to:
  /// **'Rounding'**
  String get rounding;

  /// Option of not rounding the durations on the timesheets
  ///
  /// In en, this message translates to:
  /// **'No rounding'**
  String get noRounding;

  /// Tooltip of the button that cycles through the rounding methods (to nearest, up, down)
  ///
  /// In en, this message translates to:
  /// **'Round: {method}'**
  String changeRoundingMethod(String method);

  /// Rounding method: to the nearest step
  ///
  /// In en, this message translates to:
  /// **'To nearest'**
  String get roundNearest;

  /// Rounding method: always up
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get roundUp;

  /// Rounding method: always down
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get roundDown;

  /// Label for the tracked time after rounding
  ///
  /// In en, this message translates to:
  /// **'Billed'**
  String get billed;

  /// Label for the earned amount
  ///
  /// In en, this message translates to:
  /// **'Earned'**
  String get earned;

  /// Label for tracked time without payment
  ///
  /// In en, this message translates to:
  /// **'Unpaid'**
  String get unpaid;

  /// Label for the earnings per tracked hour
  ///
  /// In en, this message translates to:
  /// **'Effective rate'**
  String get effectiveRate;

  /// Description of the effective rate
  ///
  /// In en, this message translates to:
  /// **'Earnings per tracked hour, including unpaid time'**
  String get effectiveRateDescription;

  /// Label for the share of tracked time that is paid
  ///
  /// In en, this message translates to:
  /// **'Paid time'**
  String get paidTime;

  /// Description of the paid time share
  ///
  /// In en, this message translates to:
  /// **'Share of the tracked time that is paid hourly or per task'**
  String get paidTimeDescription;

  /// Column label for the start and end time of a recording
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get time;

  /// Column label for the duration of a recording
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get duration;

  /// Column label for the hourly rate or payment per task of a recording
  ///
  /// In en, this message translates to:
  /// **'Rate'**
  String get rate;

  /// Column label for the earned amount of a recording
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// Shown for recordings without description
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get noDescription;

  /// Tooltip of the menu for exporting the shown timesheet
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get exportTimesheet;

  /// Menu item that saves the shown timesheet as a CSV file
  ///
  /// In en, this message translates to:
  /// **'Export to CSV'**
  String get exportToCsv;

  /// Menu item that saves the shown timesheet as a PDF file
  ///
  /// In en, this message translates to:
  /// **'Export to PDF'**
  String get exportToPdf;

  /// Shown after a timesheet was exported to a file
  ///
  /// In en, this message translates to:
  /// **'Timesheet saved'**
  String get timesheetSaved;

  /// Page number in the footer of an exported PDF
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {pages}'**
  String pageOf(int page, int pages);

  /// Creation date in the footer of an exported PDF
  ///
  /// In en, this message translates to:
  /// **'Created on {date}'**
  String createdOn(String date);

  /// Note on an exported PDF explaining the rounding, e.g. 'Durations rounded to 15 min (Up)'
  ///
  /// In en, this message translates to:
  /// **'Durations rounded to {minutes} min ({method})'**
  String roundedTo(String method, int minutes);

  /// Label of the setting for the currency symbol shown with earnings
  ///
  /// In en, this message translates to:
  /// **'Currency symbol'**
  String get currencySymbol;

  /// Description of the currency symbol setting
  ///
  /// In en, this message translates to:
  /// **'Shown with the earnings on the timesheets'**
  String get currencySymbolDescription;

  /// Label of the setting for the day each week starts with
  ///
  /// In en, this message translates to:
  /// **'First day of the week'**
  String get firstDayOfWeek;

  /// Description of the first day of the week setting
  ///
  /// In en, this message translates to:
  /// **'Used by the calendar, statistics, timesheets and date pickers'**
  String get firstDayOfWeekDescription;

  /// Option of the first day of the week setting to use the day of the region of the device
  ///
  /// In en, this message translates to:
  /// **'Regional default ({weekday})'**
  String firstDayOfWeekRegionDefault(String weekday);

  /// Hourly rate, e.g. €50/h
  ///
  /// In en, this message translates to:
  /// **'{amount}/h'**
  String ratePerHour(String amount);

  /// Payment per task, e.g. €500/task
  ///
  /// In en, this message translates to:
  /// **'{amount}/task'**
  String ratePerTask(String amount);

  /// Duration in minutes, e.g. a rounding step
  ///
  /// In en, this message translates to:
  /// **'{minutes} min'**
  String minutesShort(int minutes);

  /// Column label for the description of a recording
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get recordingDescription;

  /// Column label for the payment type of a recording
  ///
  /// In en, this message translates to:
  /// **'Payment'**
  String get payment;

  /// Title of the Sankey chart showing how planned time per project was actually spent
  ///
  /// In en, this message translates to:
  /// **'Where planned time went'**
  String get planFlow;

  /// Subtitle of the Sankey chart showing how planned time per project was actually spent
  ///
  /// In en, this message translates to:
  /// **'Flow from planned to tracked time per project'**
  String get planFlowDescription;

  /// Planned time during which nothing was tracked
  ///
  /// In en, this message translates to:
  /// **'Not tracked'**
  String get notTracked;

  /// Title of the table showing the deviation of tracked from planned time per project
  ///
  /// In en, this message translates to:
  /// **'Deviation per project'**
  String get deviationPerProject;

  /// Shown when a chart has no data
  ///
  /// In en, this message translates to:
  /// **'No data for this period'**
  String get noDataForPeriod;

  /// Duration in hours
  ///
  /// In en, this message translates to:
  /// **'{hours} h'**
  String hoursShort(String hours);

  /// Short label of a calendar week
  ///
  /// In en, this message translates to:
  /// **'CW {week}'**
  String calendarWeekShort(int week);

  /// Label for the current week
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get thisWeek;

  /// Label for the current month
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get thisMonth;

  /// Label for the last day with tracked time
  ///
  /// In en, this message translates to:
  /// **'Last recorded'**
  String get lastRecorded;

  /// Label for the number of tasks that are not done
  ///
  /// In en, this message translates to:
  /// **'Open tasks'**
  String get openTasks;

  /// Tasks section label
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get tasks;

  /// Progress of the tasks of a project
  ///
  /// In en, this message translates to:
  /// **'{done} / {total} tasks'**
  String tasksDone(int done, int total);

  /// Shown instead of the task progress when a project has no tasks
  ///
  /// In en, this message translates to:
  /// **'No tasks'**
  String get noTasks;

  /// Short summary of the tracked time of a project
  ///
  /// In en, this message translates to:
  /// **'{week} h this week · {total} h total'**
  String projectQuickStats(String week, String total);

  /// Heatmap legend label for little tracked time
  ///
  /// In en, this message translates to:
  /// **'Less'**
  String get less;

  /// Heatmap legend label for much tracked time
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get more;

  /// Add recording dialog title
  ///
  /// In en, this message translates to:
  /// **'Add Recording'**
  String get addRecording;

  /// Edit recording dialog title
  ///
  /// In en, this message translates to:
  /// **'Edit Recording'**
  String get editRecording;

  /// Delete recording dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete Recording'**
  String get deleteRecording;

  /// Confirmation message when deleting a recording
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this recording?'**
  String get deleteRecordingConfirmation;

  /// Shown instead of the end time of a recording that is still running
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get recordingRunning;

  /// Validation message when the start time of a recording is in the future
  ///
  /// In en, this message translates to:
  /// **'Start time must not be in the future.'**
  String get startTimeMustNotBeInFuture;

  /// Title of the CalDAV access settings
  ///
  /// In en, this message translates to:
  /// **'CalDAV Access'**
  String get calDavAccess;

  /// Explanation of the CalDAV access settings
  ///
  /// In en, this message translates to:
  /// **'Calendar apps can show and change your timeblocks. Use one of the following URLs together with the username and password of an access entry.'**
  String get calDavAccessDescription;

  /// Label of the CalDAV root URL
  ///
  /// In en, this message translates to:
  /// **'Server (automatic discovery)'**
  String get calDavDiscoveryUrl;

  /// Title of the collapsed section with the CalDAV URLs of the calendars
  ///
  /// In en, this message translates to:
  /// **'More URLs'**
  String get calDavMoreUrls;

  /// Label of the CalDAV calendar home URL
  ///
  /// In en, this message translates to:
  /// **'All calendars'**
  String get calDavAllCalendarsUrl;

  /// Label of the CalDAV URL of a single project
  ///
  /// In en, this message translates to:
  /// **'Calendar \"{name}\"'**
  String calDavCalendarUrl(String name);

  /// Shown when there are no CalDAV access entries
  ///
  /// In en, this message translates to:
  /// **'No access entries yet'**
  String get calDavNoAccessEntries;

  /// Button label to add a CalDAV access entry
  ///
  /// In en, this message translates to:
  /// **'Add access'**
  String get calDavAddAccess;

  /// Label of the name of a CalDAV access entry (e.g. the device it is used on)
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get calDavAccessName;

  /// Shown for CalDAV access entries without a name
  ///
  /// In en, this message translates to:
  /// **'Unnamed access'**
  String get calDavUnnamedAccess;

  /// Expiry of a CalDAV access entry
  ///
  /// In en, this message translates to:
  /// **'Valid until {date} (extended on use)'**
  String calDavValidUntil(String date);

  /// Delete CalDAV access dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete CalDAV access'**
  String get calDavDeleteAccess;

  /// Confirmation message when deleting a CalDAV access entry
  ///
  /// In en, this message translates to:
  /// **'Calendar apps using this access will no longer be able to sync. Are you sure?'**
  String get calDavDeleteAccessConfirmation;

  /// Copy to clipboard tooltip
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// Shown after something was copied to the clipboard
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copiedToClipboard;

  /// Error message when sessionId is missing
  ///
  /// In en, this message translates to:
  /// **'sessionId is required'**
  String get sessionIdRequired;

  /// Title of the pro status card in the settings
  ///
  /// In en, this message translates to:
  /// **'Pro status'**
  String get premiumStatus;

  /// Label of the free state
  ///
  /// In en, this message translates to:
  /// **'Free'**
  String get premiumStateFree;

  /// Label of the trial state
  ///
  /// In en, this message translates to:
  /// **'Trial'**
  String get premiumStateDemo;

  /// Label of the pro state
  ///
  /// In en, this message translates to:
  /// **'Pro'**
  String get premiumStatePremium;

  /// Description of the free pro state
  ///
  /// In en, this message translates to:
  /// **'This is an open source passion project. Please consider supporting it.'**
  String get premiumFreeDescription;

  /// Description of the trial state
  ///
  /// In en, this message translates to:
  /// **'All pro features are unlocked during the trial period.'**
  String get premiumDemoDescription;

  /// Description of the pro state
  ///
  /// In en, this message translates to:
  /// **'All pro features are unlocked. Thank you for supporting TimeSquirrel!'**
  String get premiumPremiumDescription;

  /// Remaining days of the trial period
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 day left} other{{count} days left}}'**
  String premiumDemoDaysLeft(int count);

  /// Remaining hours of the trial period (shown when less than a day is left)
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour left} other{{count} hours left}}'**
  String premiumDemoHoursLeft(int count);

  /// End date of the trial period
  ///
  /// In en, this message translates to:
  /// **'Ends on {date}'**
  String premiumDemoEndsOn(String date);

  /// Title of the shop screen and the button that opens it
  ///
  /// In en, this message translates to:
  /// **'Shop'**
  String get shop;

  /// Title of the header of the shop
  ///
  /// In en, this message translates to:
  /// **'Support TimeSquirrel'**
  String get shopHeaderTitle;

  /// Text of the header of the shop. {openSource} is replaced by a link with the text of shopHeaderOpenSource that leads to the source code
  ///
  /// In en, this message translates to:
  /// **'TimeSquirrel is {openSource} and developed as a passion project. Please consider supporting its development.'**
  String shopHeaderText(String openSource);

  /// Link text in the header of the shop that leads to the source code (see shopHeaderText)
  ///
  /// In en, this message translates to:
  /// **'open source'**
  String get shopHeaderOpenSource;

  /// Plan of the shop that unlocks Pro on this platform
  ///
  /// In en, this message translates to:
  /// **'This platform'**
  String get shopPlanDevice;

  /// Short summary of the plan that unlocks Pro on this platform
  ///
  /// In en, this message translates to:
  /// **'Pro on {platform}'**
  String shopPlanDeviceSummary(String platform);

  /// Plan of the shop that unlocks Pro on all devices connected via sync
  ///
  /// In en, this message translates to:
  /// **'All synced devices'**
  String get shopPlanSync;

  /// Short summary of what the plan for all synced devices adds to the plan before it
  ///
  /// In en, this message translates to:
  /// **'+ Pro on all your synced devices'**
  String get shopPlanSyncSummary;

  /// Plan of the shop for the cloud sync subscription
  ///
  /// In en, this message translates to:
  /// **'Cloud sync'**
  String get shopPlanCloud;

  /// Short summary of what the cloud sync plan adds to the plan before it
  ///
  /// In en, this message translates to:
  /// **'+ Cloud sync, no own server needed'**
  String get shopPlanCloudSummary;

  /// Plan of the shop that unlocks Pro for all members of a team with up to {count} members
  ///
  /// In en, this message translates to:
  /// **'Team of up to {count}'**
  String shopPlanTeam5(int count);

  /// Short summary of what the plan for small teams adds to the plans before it
  ///
  /// In en, this message translates to:
  /// **'+ For your team of up to {count} members'**
  String shopPlanTeam5Summary(int count);

  /// Plan of the shop that unlocks Pro for all members of a team, however many there are
  ///
  /// In en, this message translates to:
  /// **'Team of any size'**
  String get shopPlanTeam;

  /// Short summary of what the team plan adds to the plan for small teams before it
  ///
  /// In en, this message translates to:
  /// **'+ For any number of members'**
  String get shopPlanTeamSummary;

  /// Status of a plan in the shop that was purchased
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get shopPlanActive;

  /// Status of a plan in the shop that is included in another purchased plan
  ///
  /// In en, this message translates to:
  /// **'Included'**
  String get shopPlanIncluded;

  /// Shown in the shop when a purchase is already active
  ///
  /// In en, this message translates to:
  /// **'Thank you for supporting this project!'**
  String get shopThankYou;

  /// Shown in the shop below the thank you message for lifetime purchases
  ///
  /// In en, this message translates to:
  /// **'Your purchase is valid forever.'**
  String get shopActiveLifetime;

  /// Shown in the shop when a higher tier purchase is already active
  ///
  /// In en, this message translates to:
  /// **'This is already included in another one of your purchases.'**
  String get shopProvidedByOtherPurchase;

  /// Shown in the shop when no packages could be found
  ///
  /// In en, this message translates to:
  /// **'There is nothing available for purchase right now.'**
  String get shopNoPackages;

  /// Shown in the shop when loading failed
  ///
  /// In en, this message translates to:
  /// **'The shop could not be loaded. Please check your internet connection.'**
  String get shopLoadingFailed;

  /// Button to try an action again
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// Package that is purchased once
  ///
  /// In en, this message translates to:
  /// **'Lifetime'**
  String get shopPackageLifetime;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get shopPackageAnnual;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'6 months'**
  String get shopPackageSixMonth;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'3 months'**
  String get shopPackageThreeMonth;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'2 months'**
  String get shopPackageTwoMonth;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get shopPackageMonthly;

  /// Subscription package
  ///
  /// In en, this message translates to:
  /// **'Weekly'**
  String get shopPackageWeekly;

  /// Button that opens the purchase page in the browser
  ///
  /// In en, this message translates to:
  /// **'Purchase'**
  String get shopPackageWebLink;

  /// Description of the button that opens the purchase page in the browser
  ///
  /// In en, this message translates to:
  /// **'Opens the purchase page in your browser'**
  String get shopPackageWebLinkDescription;

  /// Shown when a purchase failed
  ///
  /// In en, this message translates to:
  /// **'The purchase failed: {error}'**
  String shopPurchaseFailed(String error);

  /// Shown in the shop while a purchase is pending
  ///
  /// In en, this message translates to:
  /// **'Your purchase has not been completed yet. Once it is completed, it will be detected automatically.'**
  String get shopPurchasePending;

  /// Button to check whether a pending purchase was completed
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get shopCheckPurchase;

  /// Shown when a pending purchase was not completed in time
  ///
  /// In en, this message translates to:
  /// **'The purchase was not completed.'**
  String get shopPurchaseExpired;

  /// Button to restore previous purchases
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get shopRestore;

  /// Shown when restoring purchases failed
  ///
  /// In en, this message translates to:
  /// **'The purchases could not be restored: {error}'**
  String shopRestoreFailed(String error);

  /// Shown when purchases were restored
  ///
  /// In en, this message translates to:
  /// **'Your purchases were restored.'**
  String get shopRestored;

  /// Shown when no purchases could be restored
  ///
  /// In en, this message translates to:
  /// **'No active purchases were found.'**
  String get shopNothingToRestore;

  /// Label of the app user id that identifies the purchases of this device
  ///
  /// In en, this message translates to:
  /// **'Purchase ID'**
  String get shopPurchaseId;

  /// Description of the purchase ID
  ///
  /// In en, this message translates to:
  /// **'Keep this ID to restore your purchases after reinstalling the app.'**
  String get shopPurchaseIdDescription;

  /// Title of the dialog to restore purchases via a purchase ID
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get shopRestoreDialogTitle;

  /// Description in the dialog to restore purchases via a purchase ID
  ///
  /// In en, this message translates to:
  /// **'Enter the purchase ID of your previous installation.'**
  String get shopRestoreDialogDescription;

  /// Shown when the entered purchase ID is invalid
  ///
  /// In en, this message translates to:
  /// **'This purchase ID is not valid for this device.'**
  String get shopInvalidPurchaseId;

  /// Title of the warning when the purchase ID is replaced while a purchase is active
  ///
  /// In en, this message translates to:
  /// **'Replace active purchase?'**
  String get shopReplaceActiveTitle;

  /// Warning when the purchase ID is replaced while a purchase is active
  ///
  /// In en, this message translates to:
  /// **'The current purchase ID has an active purchase. It will be lost unless you keep the current purchase ID. Continue anyway?'**
  String get shopReplaceActiveDescription;

  /// Title of the dialog shown after a purchase
  ///
  /// In en, this message translates to:
  /// **'Save your purchase ID'**
  String get shopSaveIdTitle;

  /// Content of the dialog shown after a purchase
  ///
  /// In en, this message translates to:
  /// **'Your purchase is linked to the following purchase ID. Store it in a safe place: you will need it to restore your purchase after reinstalling the app.'**
  String get shopSaveIdDescription;

  /// Button that closes a dialog
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Button to confirm a dialog
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// Button and title of the screen to buy Pro
  ///
  /// In en, this message translates to:
  /// **'Get Pro'**
  String get buyPro;

  /// Button to the screen to buy Pro when Pro is already active
  ///
  /// In en, this message translates to:
  /// **'Manage Pro'**
  String get managePro;

  /// Tab for the lifetime Pro purchase of this platform
  ///
  /// In en, this message translates to:
  /// **'This platform'**
  String get proThisPlatform;

  /// Tab for Pro subscriptions of all synced devices
  ///
  /// In en, this message translates to:
  /// **'All synced devices'**
  String get proAllSyncedDevices;

  /// Description of the lifetime purchase on platforms with app stores
  ///
  /// In en, this message translates to:
  /// **'Unlocks Pro on a single platform with a one-time purchase. It is valid on this device and on other devices of the same platform that use the same store account.'**
  String get proDeviceStoreDescription;

  /// Description of the lifetime purchase on platforms without app store
  ///
  /// In en, this message translates to:
  /// **'Unlocks Pro on every device on {platform}.'**
  String proDeviceDescription(String platform);

  /// Description of the purchase for all synced devices
  ///
  /// In en, this message translates to:
  /// **'Unlocks Pro on all devices that are synced with this account, on every platform.'**
  String get proSyncDescription;

  /// Shown when the device subscription is active
  ///
  /// In en, this message translates to:
  /// **'Pro is active on this device. Thank you for your support!'**
  String get proActiveDevice;

  /// Shown when the purchase for all synced devices is active
  ///
  /// In en, this message translates to:
  /// **'Pro is active on all synced devices. Thank you for your support!'**
  String get proActiveSync;

  /// Description of the team plan on self hosted servers
  ///
  /// In en, this message translates to:
  /// **'Unlocks Pro for every member of your team, on all of their devices.'**
  String get proTeamDescription;

  /// Description of the team plan on the cloud server
  ///
  /// In en, this message translates to:
  /// **'Unlocks Cloud sync and Pro for every member of your team, on all of their devices.'**
  String get proTeamCloudDescription;

  /// Description of the plan for small teams on self hosted servers
  ///
  /// In en, this message translates to:
  /// **'Unlocks Pro for every member of your team, on all of their devices, as long as the team has no more than {count} members.'**
  String proTeam5Description(int count);

  /// Description of the plan for small teams on the cloud server
  ///
  /// In en, this message translates to:
  /// **'Unlocks Cloud sync and Pro for every member of your team, on all of their devices, as long as the team has no more than {count} members.'**
  String proTeam5CloudDescription(int count);

  /// Warning in the shop when the team is too large for the plan for small teams
  ///
  /// In en, this message translates to:
  /// **'Your team has {count} members, so this plan does not unlock anything for it. Choose a team of any size instead.'**
  String proTeam5TooManyMembers(int count);

  /// Shown when the team purchase is active on a self hosted server
  ///
  /// In en, this message translates to:
  /// **'Pro is active for every member of your team. Thank you for your support!'**
  String get proActiveTeam;

  /// Shown when the team purchase is active on the cloud server
  ///
  /// In en, this message translates to:
  /// **'Cloud sync and Pro are unlocked for every member of your team. Thank you for your support!'**
  String get proActiveTeamCloud;

  /// Lifetime purchase of Pro for the current platform
  ///
  /// In en, this message translates to:
  /// **'Unlock Pro only for {platform}'**
  String proUnlockForPlatform(String platform);

  /// Yearly subscription
  ///
  /// In en, this message translates to:
  /// **'Yearly'**
  String get proYearly;

  /// One-time purchase that never expires
  ///
  /// In en, this message translates to:
  /// **'Lifetime'**
  String get proLifetime;

  /// Monthly subscription
  ///
  /// In en, this message translates to:
  /// **'Monthly'**
  String get proMonthly;

  /// Saving compared to the monthly subscription
  ///
  /// In en, this message translates to:
  /// **'Save {percent} %'**
  String proSave(int percent);

  /// Button to restore previous purchases
  ///
  /// In en, this message translates to:
  /// **'Restore purchases'**
  String get proRestore;

  /// Shown after purchases were restored and a subscription is active
  ///
  /// In en, this message translates to:
  /// **'Purchases restored'**
  String get proRestored;

  /// Shown after restoring when no purchase is active
  ///
  /// In en, this message translates to:
  /// **'No active purchase found'**
  String get proNothingRestored;

  /// Label of the id that is needed to restore the purchase of this platform
  ///
  /// In en, this message translates to:
  /// **'Purchase ID'**
  String get proPurchaseId;

  /// Explains why the purchase id is shown
  ///
  /// In en, this message translates to:
  /// **'Please keep this ID. You need it to restore your purchase if you reinstall the app or lose your data.'**
  String get proAppUserIdDescription;

  /// Title of the dialog that is shown after a purchase on platforms where purchases cannot be restored by a store
  ///
  /// In en, this message translates to:
  /// **'Save your purchase ID'**
  String get proSaveAppUserIdTitle;

  /// Asks the user to save the purchase id
  ///
  /// In en, this message translates to:
  /// **'Thank you for your purchase! On {platform}, purchases cannot be restored automatically. Keep this ID in a safe place: You need it to restore Pro if you reinstall the app or lose your data.'**
  String proSaveAppUserIdDescription(String platform);

  /// Button to confirm that the purchase id was saved
  ///
  /// In en, this message translates to:
  /// **'I saved it'**
  String get proAppUserIdSaved;

  /// Description of the dialog to restore a purchase with its purchase id
  ///
  /// In en, this message translates to:
  /// **'Enter the purchase ID that was shown after your purchase on {platform}.'**
  String proRestoreWithAppUserIdDescription(String platform);

  /// Error when the entered purchase id is invalid or belongs to another platform
  ///
  /// In en, this message translates to:
  /// **'This is not a purchase ID of {platform}'**
  String proWrongAppUserId(String platform);

  /// Shown on platforms where purchases are made via a web page
  ///
  /// In en, this message translates to:
  /// **'The purchase is completed in your browser. The status is updated when you return to the app.'**
  String get proBuyInBrowser;

  /// Shown when purchases are not configured
  ///
  /// In en, this message translates to:
  /// **'Purchases are not available in this version of the app.'**
  String get proUnavailable;

  /// Shown when no subscriptions could be loaded
  ///
  /// In en, this message translates to:
  /// **'No purchase options are available at the moment.'**
  String get proNoPackages;

  /// Label of the sync indicator while a sync is running
  ///
  /// In en, this message translates to:
  /// **'Syncing…'**
  String get syncing;

  /// Label of the sync indicator after a successful sync
  ///
  /// In en, this message translates to:
  /// **'Synced'**
  String get synced;

  /// Server error message for unexpected errors
  ///
  /// In en, this message translates to:
  /// **'An unknown error occurred on the server'**
  String get errorUnknown;

  /// Server error message when the credentials of the device are invalid
  ///
  /// In en, this message translates to:
  /// **'This device is no longer connected to the sync account. Please set up sync again'**
  String get errorNoPermission;

  /// Server error message when cloud sync is used without an active subscription
  ///
  /// In en, this message translates to:
  /// **'Your cloud sync subscription has expired'**
  String get errorPaymentExpired;

  /// Server error message when checking a purchase failed
  ///
  /// In en, this message translates to:
  /// **'The purchase could not be verified. Please try again later'**
  String get errorPaymentCheckFailed;

  /// Server error message when a request contains invalid values
  ///
  /// In en, this message translates to:
  /// **'The server received invalid data'**
  String get errorInvalidInput;

  /// Server error message when a purchase that a team uses is set for a sync account by someone else
  ///
  /// In en, this message translates to:
  /// **'This purchase is used by a team. Only the team member who added it to the team can use it for their sync account'**
  String get purchaseIdUsedByTeam;

  /// Button of the cloud sync card that lets the sync account use the subscription of this device
  ///
  /// In en, this message translates to:
  /// **'Activate purchase'**
  String get cloudUsePurchase;

  /// Title of the dialog that asks whether the sync account should use the purchase of this device
  ///
  /// In en, this message translates to:
  /// **'Use purchase for sync account?'**
  String get purchaseActivateAccountTitle;

  /// Message of the dialog that asks whether the sync account should use the purchase of this device
  ///
  /// In en, this message translates to:
  /// **'All devices of your sync account can then use your purchase. Any existing purchase in the account is replaced.'**
  String get purchaseActivateAccountMessage;

  /// Shown after the sync account was set to use the purchase of this device
  ///
  /// In en, this message translates to:
  /// **'Your sync account now uses your purchase'**
  String get purchaseActivatedAccount;

  /// Title of the dialog that asks whether the team should use the team subscription of this device
  ///
  /// In en, this message translates to:
  /// **'Use subscription for team?'**
  String get purchaseActivateTeamTitle;

  /// Message of the dialog that asks whether the team should use the team subscription of this device
  ///
  /// In en, this message translates to:
  /// **'All members of your team can then use your team subscription. If the team uses another subscription, it is replaced. If you leave the team, the team loses your subscription.'**
  String get purchaseActivateTeamMessage;

  /// Shown after the team was set to use the team subscription of this device
  ///
  /// In en, this message translates to:
  /// **'Your team now uses your team subscription'**
  String get purchaseActivatedTeam;

  /// Confirms that the sync account or team should use the purchase of this device
  ///
  /// In en, this message translates to:
  /// **'Use'**
  String get purchaseActivate;

  /// Declines that the sync account or team should use the purchase of this device
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get purchaseActivateLater;

  /// Title of the team setting that lets the team use the team subscription of this device
  ///
  /// In en, this message translates to:
  /// **'Team subscription'**
  String get teamSubscription;

  /// Subtitle of the team subscription setting while the team does not use the subscription of this device
  ///
  /// In en, this message translates to:
  /// **'Let the team use your team subscription'**
  String get teamSubscriptionUse;

  /// Button that opens the screen for buying cloud sync
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// Remaining days of the free trial of the cloud sync
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Your cloud sync trial ends today} =1{Your cloud sync trial ends in 1 day} other{Your cloud sync trial ends in {count} days}}'**
  String cloudTrialDaysLeft(int count);

  /// Shown when the trial or subscription of the cloud sync expired
  ///
  /// In en, this message translates to:
  /// **'Your cloud sync has expired. Syncing is paused until you unlock it again.'**
  String get cloudExpired;

  /// Title of the screen for buying cloud sync
  ///
  /// In en, this message translates to:
  /// **'Unlock cloud sync'**
  String get buyCloud;

  /// Description of the cloud sync subscription
  ///
  /// In en, this message translates to:
  /// **'Unlocks syncing via the cloud server as well as Pro for all synced devices.'**
  String get cloudDescription;

  /// Shown when a cloud sync subscription is active
  ///
  /// In en, this message translates to:
  /// **'Cloud sync and Pro are unlocked on all synced devices. Thank you for your support!'**
  String get cloudActive;

  /// Shown when the server did not find the cloud sync or team subscription after a purchase
  ///
  /// In en, this message translates to:
  /// **'The purchase could not be confirmed by the server yet. Please try again later.'**
  String get cloudPaymentNotConfirmed;

  /// Header for general settings
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get general;

  /// Header of the settings card that shows information about the app
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// Label of the current app version in the settings
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get appVersion;

  /// Label of the link to the source code repository in the settings
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get sourceCode;

  /// Button in the settings that opens the page to create an issue for the project
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get reportProblem;

  /// Title of the team screen and its drawer entry
  ///
  /// In en, this message translates to:
  /// **'Team'**
  String get team;

  /// Explains the team feature
  ///
  /// In en, this message translates to:
  /// **'Share projects with your team. Finish tasks and track your time together.'**
  String get teamDescription;

  /// Shown on the team screen if sync is not enabled
  ///
  /// In en, this message translates to:
  /// **'Teams are shared via the sync server. Please enable sync first.'**
  String get teamNeedsSync;

  /// Button that opens the sync settings on the team screen
  ///
  /// In en, this message translates to:
  /// **'Set up sync'**
  String get teamSetUpSync;

  /// Label of the text field for the name of the user in a team
  ///
  /// In en, this message translates to:
  /// **'Your name'**
  String get teamUserName;

  /// Helper text of the name of the user in a team
  ///
  /// In en, this message translates to:
  /// **'Shown to the other members of your team'**
  String get teamUserNameDescription;

  /// Button and dialog title to change the name of the user that is shown to the other team members
  ///
  /// In en, this message translates to:
  /// **'Change your name'**
  String get changeTeamUserName;

  /// Button to request to join a team
  ///
  /// In en, this message translates to:
  /// **'Join team'**
  String get joinTeam;

  /// Button to create a new team
  ///
  /// In en, this message translates to:
  /// **'Create team'**
  String get createTeam;

  /// Confirmation message before creating a new team
  ///
  /// In en, this message translates to:
  /// **'Do you want to create the team \"{name}\"?'**
  String createTeamConfirmation(String name);

  /// Label of the name of a team
  ///
  /// In en, this message translates to:
  /// **'Team name'**
  String get teamName;

  /// Tooltip of the button to change the name of the team
  ///
  /// In en, this message translates to:
  /// **'Change team name'**
  String get changeTeamName;

  /// Title of a pending request to join a team
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get teamRequestPending;

  /// Date of a pending request to join a team
  ///
  /// In en, this message translates to:
  /// **'Requested on {date}'**
  String teamRequestDate(String date);

  /// Explains what to do with the join code of a team request
  ///
  /// In en, this message translates to:
  /// **'Give this code to an admin of the team. They can add you in the team settings.'**
  String get teamJoinCodeInstructions;

  /// Button to cancel a pending request to join a team
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get cancelTeamRequest;

  /// Tab with the projects of the team
  ///
  /// In en, this message translates to:
  /// **'Team projects'**
  String get teamProjects;

  /// Tab with the settings of the team
  ///
  /// In en, this message translates to:
  /// **'Team settings'**
  String get teamSettings;

  /// Button to create a project that is shared with the team
  ///
  /// In en, this message translates to:
  /// **'Add team project'**
  String get addTeamProject;

  /// Button to add a user to the team via the join code of their request
  ///
  /// In en, this message translates to:
  /// **'Add team member'**
  String get addTeamMember;

  /// Explains how to add a team member
  ///
  /// In en, this message translates to:
  /// **'Enter the code that is shown on the device of the new member'**
  String get addTeamMemberDescription;

  /// Asks to confirm the user that requested to join the team
  ///
  /// In en, this message translates to:
  /// **'Do you want to add {userLabel} to the team?'**
  String addTeamMemberConfirmation(String userLabel);

  /// Shown after a team member was added
  ///
  /// In en, this message translates to:
  /// **'{userLabel} was added to the team'**
  String addTeamMemberSuccess(String userLabel);

  /// Header of the list of team members
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get teamMembers;

  /// Header of the list of team members when the team subscription allows only {limit} members
  ///
  /// In en, this message translates to:
  /// **'Members ({count} of {limit})'**
  String teamMembersWithLimit(int count, int limit);

  /// Title of the dialog when a member is added to a team that reached the member limit of its subscription
  ///
  /// In en, this message translates to:
  /// **'Your team is full'**
  String get teamFullTitle;

  /// Text of the dialog when a member is added to a team that reached the member limit of its subscription
  ///
  /// In en, this message translates to:
  /// **'Your team subscription covers up to {limit} members. Upgrade to a plan for teams of any size to add more.'**
  String teamFullDescription(int limit);

  /// Button that opens the shop with the plan for teams of any size
  ///
  /// In en, this message translates to:
  /// **'Upgrade'**
  String get teamFullUpgrade;

  /// Server error message when a member is added to a team that reached the member limit of its subscription
  ///
  /// In en, this message translates to:
  /// **'Your team subscription does not allow more members'**
  String get teamFull;

  /// Warning after a team subscription was activated for a team that has more members than it allows
  ///
  /// In en, this message translates to:
  /// **'Your team has {count} members, but this team subscription only covers {limit}. It applies once enough members left the team.'**
  String teamPaymentTooManyMembers(int count, int limit);

  /// Name of the user in the list of team members
  ///
  /// In en, this message translates to:
  /// **'{userLabel} (you)'**
  String teamMemberSelf(String userLabel);

  /// Team members that can change everything and manage the team
  ///
  /// In en, this message translates to:
  /// **'Admin'**
  String get teamPermissionAdmin;

  /// Removes a member from the team
  ///
  /// In en, this message translates to:
  /// **'Remove from team'**
  String get removeTeamMember;

  /// Asks to confirm removing a team member
  ///
  /// In en, this message translates to:
  /// **'Do you want to remove {userLabel} from the team?'**
  String removeTeamMemberConfirmation(String userLabel);

  /// Confirms removing something
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// Button to leave the team
  ///
  /// In en, this message translates to:
  /// **'Leave team'**
  String get leaveTeam;

  /// Asks to confirm leaving the team
  ///
  /// In en, this message translates to:
  /// **'Do you want to leave the team? The team projects will be removed from your devices.'**
  String get leaveTeamConfirmation;

  /// Asks to confirm leaving the team as its last member
  ///
  /// In en, this message translates to:
  /// **'You are the last member of the team. If you leave, the team will be deleted with all its projects and entries.'**
  String get leaveTeamDeleteConfirmation;

  /// Shown when the last admin tries to leave a team with other members
  ///
  /// In en, this message translates to:
  /// **'You are the last admin of the team. Make another member admin before you leave the team.'**
  String get leaveTeamLastAdmin;

  /// Title of the dialog when the user changes an entry of another team member
  ///
  /// In en, this message translates to:
  /// **'No permission'**
  String get teamNoPermissionTitle;

  /// Shown when the user changes an entry of another team member
  ///
  /// In en, this message translates to:
  /// **'This entry belongs to another member of the team. You do not have the permission to change it.'**
  String get teamNoPermission;

  /// Shown when the user changes a recording of another team member
  ///
  /// In en, this message translates to:
  /// **'This recording belongs to another member of the team. Only admins can change it.'**
  String get teamNoPermissionRecording;

  /// Server error message
  ///
  /// In en, this message translates to:
  /// **'You are already part of a team'**
  String get alreadyInTeam;

  /// Server error message
  ///
  /// In en, this message translates to:
  /// **'You are not part of a team'**
  String get notInTeam;

  /// Server error message when the last admin would be removed or demoted
  ///
  /// In en, this message translates to:
  /// **'The team needs at least one admin'**
  String get lastAdmin;

  /// Server error message
  ///
  /// In en, this message translates to:
  /// **'Please cancel your pending team request first'**
  String get pendingTeamRequest;

  /// Server error message
  ///
  /// In en, this message translates to:
  /// **'The user is not part of the team'**
  String get userNotInTeam;

  /// Server error message
  ///
  /// In en, this message translates to:
  /// **'Unknown permission'**
  String get permissionInvalid;

  /// Server error message for invalid user or team names
  ///
  /// In en, this message translates to:
  /// **'Please enter a name with at most 100 characters'**
  String get labelInvalid;

  /// Server error message when a change of a team entry was refused
  ///
  /// In en, this message translates to:
  /// **'Some of your changes were reverted because you are not allowed to change these entries of your team'**
  String get errorNoEntryPermission;

  /// Shown when the user adds an entry to a team project without the permission
  ///
  /// In en, this message translates to:
  /// **'You do not have the permission to add this to team projects.'**
  String get teamNoCreatePermission;

  /// Menu entry that opens the permissions of a team member
  ///
  /// In en, this message translates to:
  /// **'Change permissions'**
  String get changeTeamPermissions;

  /// Title of the dialog with the permissions of a team member
  ///
  /// In en, this message translates to:
  /// **'Permissions of {userLabel}'**
  String teamPermissionsOf(String userLabel);

  /// Explains the admin permission of a team member
  ///
  /// In en, this message translates to:
  /// **'Can manage the team and change everything'**
  String get teamPermissionAdminDescription;

  /// Column of the permissions to see the entries of other team members
  ///
  /// In en, this message translates to:
  /// **'See others\''**
  String get teamPermissionRead;

  /// Column of the permissions to change the entries of other team members
  ///
  /// In en, this message translates to:
  /// **'Change others\''**
  String get teamPermissionWriteOthers;

  /// Column of the permissions to add entries to team projects
  ///
  /// In en, this message translates to:
  /// **'Add new'**
  String get teamPermissionCreate;

  /// Explains the permissions of team members
  ///
  /// In en, this message translates to:
  /// **'Members can always see and change their own entries. Team projects are visible to everyone. Recordings of others can only be changed by admins.'**
  String get teamPermissionsDescription;

  /// Summary of a team member without permissions
  ///
  /// In en, this message translates to:
  /// **'Can only see team projects'**
  String get teamNoPermissions;

  /// Button to check whether a team admin approved the request to join the team
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get teamRequestRefresh;

  /// Menu entry to show the calendar of a team member
  ///
  /// In en, this message translates to:
  /// **'View calendar'**
  String get viewTeamMemberCalendar;

  /// Section of the team statistics about the tracked time per member and project
  ///
  /// In en, this message translates to:
  /// **'Members and projects'**
  String get membersAndProjects;

  /// Number of team members that tracked time in the selected period
  ///
  /// In en, this message translates to:
  /// **'Active members'**
  String get activeMembers;

  /// Tooltip of the number of active team members
  ///
  /// In en, this message translates to:
  /// **'Team members that tracked time in this period'**
  String get activeMembersDescription;

  /// Title of the chart showing the tracked time per team member and project
  ///
  /// In en, this message translates to:
  /// **'Time per member'**
  String get timePerMember;

  /// Title of the table showing the tracked time of each team member per project
  ///
  /// In en, this message translates to:
  /// **'Time per member and project'**
  String get timePerMemberAndProject;

  /// Column header of the team member in team statistics tables
  ///
  /// In en, this message translates to:
  /// **'Member'**
  String get teamMember;

  /// Name of a user that left the team but whose team recordings are still there
  ///
  /// In en, this message translates to:
  /// **'Former member'**
  String get formerTeamMember;

  /// Tooltip of the button next to a team task that assigns it to a team member
  ///
  /// In en, this message translates to:
  /// **'Assign'**
  String get assignTask;

  /// Title of the dialog for choosing the team member a task is assigned to
  ///
  /// In en, this message translates to:
  /// **'Assign task to'**
  String get assignTaskTitle;

  /// Option in the assign dialog that assigns the task to the user
  ///
  /// In en, this message translates to:
  /// **'Assign to myself'**
  String get assignToMyself;

  /// Option in the assign dialog that removes the assignment of the task
  ///
  /// In en, this message translates to:
  /// **'Remove assignment'**
  String get removeAssignment;

  /// Title of the dialog that lists the tasks that team members assigned to the user since the last sync
  ///
  /// In en, this message translates to:
  /// **'Tasks assigned to you'**
  String get assignedTasksTitle;

  /// Hint of the search field of the tasks screen
  ///
  /// In en, this message translates to:
  /// **'Search tasks'**
  String get taskFilterSearch;

  /// Filter of the tasks screen that shows open and completed tasks
  ///
  /// In en, this message translates to:
  /// **'All tasks'**
  String get taskFilterAll;

  /// Filter of the tasks screen that shows the tasks that are not done
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get taskFilterOpen;

  /// Filter of the tasks screen that shows the done tasks
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get taskFilterCompleted;

  /// Label of the dropdown of the tasks screen that filters by the team member a task is assigned to
  ///
  /// In en, this message translates to:
  /// **'Assigned to'**
  String get taskFilterAssignedTo;

  /// Option of the assignment filter of the tasks screen that shows all tasks, assigned or not
  ///
  /// In en, this message translates to:
  /// **'Anyone'**
  String get taskFilterAnyone;

  /// Tooltip of the button next to a task that opens the task dialog
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get taskOptions;

  /// Confirmation message when deleting a task without title that has a description
  ///
  /// In en, this message translates to:
  /// **'The description of this task will be deleted as well. Are you sure?'**
  String get deleteTaskWithDescriptionConfirmation;

  /// Tooltip of the visibility button of the task list while all tasks are shown
  ///
  /// In en, this message translates to:
  /// **'All tasks are shown'**
  String get doneTasksShown;

  /// Tooltip of the visibility button of the task list while open tasks and the tasks completed on that day are shown
  ///
  /// In en, this message translates to:
  /// **'Only done tasks of the day are shown'**
  String get doneTasksOfDayShown;

  /// Tooltip of the visibility button of the task list while done tasks are hidden
  ///
  /// In en, this message translates to:
  /// **'Done tasks are hidden'**
  String get doneTasksHidden;

  /// Tooltip of the button of the task list that deletes the done tasks, and title of its confirmation dialog
  ///
  /// In en, this message translates to:
  /// **'Remove all done tasks'**
  String get removeDoneTasks;

  /// Confirmation message when deleting all done tasks of a project
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 done task will be deleted. Are you sure?} other{{count} done tasks will be deleted, including hidden ones. Are you sure?}}'**
  String removeDoneTasksConfirmation(int count);

  /// Shown on the tasks screen if no task matches the filters
  ///
  /// In en, this message translates to:
  /// **'No matching tasks'**
  String get noMatchingTasks;

  /// Title of the Sankey chart showing how the tracked time of each team member is spread over the projects
  ///
  /// In en, this message translates to:
  /// **'Who works on what'**
  String get memberProjectFlow;

  /// Subtitle of the Sankey chart showing the tracked time from team members to projects
  ///
  /// In en, this message translates to:
  /// **'Flow from team members to the projects they tracked time on'**
  String get memberProjectFlowDescription;

  /// Explanation of the planning section of the team statistics
  ///
  /// In en, this message translates to:
  /// **'All team timeblocks are the shared plan of the team and count as planned time for every member'**
  String get teamPlanDescription;

  /// Title of the table showing how much of each member's tracked time lies within the team timeblocks
  ///
  /// In en, this message translates to:
  /// **'Plan adherence per member'**
  String get planAdherencePerMember;

  /// Subtitle of the plan adherence table per team member
  ///
  /// In en, this message translates to:
  /// **'How much of the tracked time of each member lies within the team timeblocks of the same project'**
  String get planAdherencePerMemberDescription;

  /// Column header: tracked time that lies within a timeblock of the same project
  ///
  /// In en, this message translates to:
  /// **'As planned'**
  String get trackedAsPlanned;

  /// Title of the list of team members that are currently tracking time
  ///
  /// In en, this message translates to:
  /// **'Working right now'**
  String get workingNow;

  /// Shown when no team member is currently tracking time
  ///
  /// In en, this message translates to:
  /// **'Nobody is tracking time right now'**
  String get nobodyWorkingNow;

  /// Start time of a recording that is still running
  ///
  /// In en, this message translates to:
  /// **'since {time}'**
  String runningSince(String time);

  /// Home screen widget: shown instead of the task list when the project has no tasks
  ///
  /// In en, this message translates to:
  /// **'No tasks'**
  String get homeWidgetNoTasks;

  /// Home screen widget: title of the widget that lists the upcoming timeblocks
  ///
  /// In en, this message translates to:
  /// **'Agenda'**
  String get homeWidgetAgenda;

  /// Home screen widget: shown instead of the agenda when there are no upcoming timeblocks
  ///
  /// In en, this message translates to:
  /// **'No upcoming timeblocks'**
  String get homeWidgetNoTimeblocks;

  /// Home screen widget: heading of the timeblocks of the next day
  ///
  /// In en, this message translates to:
  /// **'Tomorrow'**
  String get homeWidgetTomorrow;

  /// Home screen widget settings: the widget is not bound to a project, but shows the project of the running recording or the active timeblock
  ///
  /// In en, this message translates to:
  /// **'Current project'**
  String get homeWidgetAutomaticProject;

  /// Home screen widget settings: explains homeWidgetAutomaticProject
  ///
  /// In en, this message translates to:
  /// **'The project of the running recording or of the current timeblock'**
  String get homeWidgetAutomaticProjectDescription;

  /// Title of the first page of the welcome dialog
  ///
  /// In en, this message translates to:
  /// **'Welcome to TimeSquirrel'**
  String get welcomeTitle;

  /// Text of the first page of the welcome dialog
  ///
  /// In en, this message translates to:
  /// **'Plan your time. Track what really happens. And see where your time really goes.'**
  String get welcomeText;

  /// Title of the page of the welcome dialog that asks whether the user is new
  ///
  /// In en, this message translates to:
  /// **'How are you starting?'**
  String get welcomeStartTitle;

  /// Option of the welcome dialog for new users
  ///
  /// In en, this message translates to:
  /// **'I\'m new to TimeSquirrel'**
  String get welcomeStartNew;

  /// Description of the welcomeStartNew option
  ///
  /// In en, this message translates to:
  /// **'Continue to read more'**
  String get welcomeStartNewDescription;

  /// Option of the welcome dialog for users who already use the app on another device
  ///
  /// In en, this message translates to:
  /// **'I already use it on another device'**
  String get welcomeStartExisting;

  /// Description of the welcomeStartExisting option
  ///
  /// In en, this message translates to:
  /// **'Connect this device to sync your data'**
  String get welcomeStartExistingDescription;

  /// Title of the page of the welcome dialog that explains the first steps
  ///
  /// In en, this message translates to:
  /// **'Your first steps'**
  String get welcomeFirstStepsTitle;

  /// Heading of the welcome dialog section that explains the planning tab of the home screen
  ///
  /// In en, this message translates to:
  /// **'The Planning tab'**
  String get welcomePlanningTitle;

  /// No description provided for @welcomePlanningText.
  ///
  /// In en, this message translates to:
  /// **'Tap a free spot in the Planning tab. Create or select a project and choose a timeframe.'**
  String get welcomePlanningText;

  /// Heading of the welcome dialog section that explains the recording tab of the home screen
  ///
  /// In en, this message translates to:
  /// **'The Recording tab'**
  String get welcomeRecordingTitle;

  /// Text of the welcome dialog section that explains the recording tab of the home screen
  ///
  /// In en, this message translates to:
  /// **'Here you track what you actually do. Start and stop a recording with one button. Add and check off tasks.'**
  String get welcomeRecordingText;

  /// Title of the page of the welcome dialog that explains breaks and changing recurring timeblocks
  ///
  /// In en, this message translates to:
  /// **'Good to know'**
  String get welcomeTipsTitle;

  /// Heading of the welcome dialog section that explains breaks
  ///
  /// In en, this message translates to:
  /// **'Breaks'**
  String get welcomeBreaksTitle;

  /// Text of the welcome dialog section that explains breaks
  ///
  /// In en, this message translates to:
  /// **'The app will automatically recognise two identical, consecutive recordings as one session with a break in between. You can also add breaks by editing a recording.'**
  String get welcomeBreaksText;

  /// Heading of the welcome dialog section that explains how changing recurring timeblocks keeps the past
  ///
  /// In en, this message translates to:
  /// **'Changing recurring timeblocks'**
  String get welcomeRecurringTitle;

  /// Text of the welcome dialog section that explains how changing recurring timeblocks keeps the past
  ///
  /// In en, this message translates to:
  /// **'Changing the time of a recurring timeblock only affects future entries. Past days keep their plan, so your statistics stay accurate.'**
  String get welcomeRecurringText;

  /// Title of the page of the welcome dialog that explains what is free
  ///
  /// In en, this message translates to:
  /// **'Free to use'**
  String get welcomeFreeTitle;

  /// Text of the page of the welcome dialog that explains what is free
  ///
  /// In en, this message translates to:
  /// **'TimeSquirrel is mostly free.\n\nOnly a few extras, such as task reminders and the floating notification, are part of Pro. You can try all of them for free during your first {days} days.'**
  String welcomeFreeText(int days);

  /// Title of the page of the welcome dialog that asks for support
  ///
  /// In en, this message translates to:
  /// **'Made with passion'**
  String get welcomeSupportTitle;

  /// Text of the page of the welcome dialog that asks for support
  ///
  /// In en, this message translates to:
  /// **'TimeSquirrel is open source and developed as a passion project. If it helps you, please consider supporting it. Every contribution keeps the project going.'**
  String get welcomeSupportText;

  /// Button of the welcome dialog that opens the shop
  ///
  /// In en, this message translates to:
  /// **'Support TimeSquirrel'**
  String get welcomeSupportButton;

  /// Button of the welcome dialog that opens the source code
  ///
  /// In en, this message translates to:
  /// **'View the source code'**
  String get welcomeSourceCode;

  /// Button of the welcome dialog that shows the next page
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get welcomeNext;

  /// Button of the welcome dialog that shows the previous page
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get welcomeBack;

  /// Button of the welcome dialog that closes it
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get welcomeSkip;

  /// Button on the last page of the welcome dialog that closes it
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get welcomeGetStarted;

  /// Tooltip of the button that opens the share links of a project
  ///
  /// In en, this message translates to:
  /// **'Share project'**
  String get shareProject;

  /// Title of the dialog with the share links of a project
  ///
  /// In en, this message translates to:
  /// **'Share {projectName}'**
  String shareProjectTitle(String projectName);

  /// Explanation in the dialog with the share links of a project
  ///
  /// In en, this message translates to:
  /// **'Anyone with a link can open the tasks of this project in the browser, without an account. Choose for each link what it allows.'**
  String get shareProjectDescription;

  /// Tooltip of the button in the task dialog that opens the share links of the task
  ///
  /// In en, this message translates to:
  /// **'Share task'**
  String get shareTask;

  /// Title of the dialog with the share links of a task
  ///
  /// In en, this message translates to:
  /// **'Share {taskTitle}'**
  String shareTaskTitle(String taskTitle);

  /// Explanation in the dialog with the share links of a task
  ///
  /// In en, this message translates to:
  /// **'Anyone with a link can open this task in the browser, without an account. The link does not show the other tasks of the project. Choose for each link what it allows.'**
  String get shareTaskDescription;

  /// Snack bar after saving the task on the page of a share link of a task
  ///
  /// In en, this message translates to:
  /// **'Task saved'**
  String get taskSaved;

  /// Title of the page that a share link of a task opens
  ///
  /// In en, this message translates to:
  /// **'Shared task'**
  String get sharedTask;

  /// Shown in the share dialog if the sync is not set up
  ///
  /// In en, this message translates to:
  /// **'Projects and tasks can only be shared once they are synced with a server.'**
  String get shareNeedsSync;

  /// Button of the share dialog that creates a new share link
  ///
  /// In en, this message translates to:
  /// **'Create link'**
  String get createShareLink;

  /// Label of a share link in the share dialog
  ///
  /// In en, this message translates to:
  /// **'Link'**
  String get shareLink;

  /// Button and dialog title for deleting a share link
  ///
  /// In en, this message translates to:
  /// **'Delete link'**
  String get deleteShareLink;

  /// Confirmation text when deleting a share link
  ///
  /// In en, this message translates to:
  /// **'The link stops working for everyone who has it. This cannot be undone.'**
  String get deleteShareLinkConfirmation;

  /// Permission of a share link of a task: the task can be changed
  ///
  /// In en, this message translates to:
  /// **'Edit task'**
  String get shareCanEditTask;

  /// Permission of a share link to add tasks
  ///
  /// In en, this message translates to:
  /// **'Add tasks'**
  String get shareCanCreate;

  /// Permission of a share link to change tasks
  ///
  /// In en, this message translates to:
  /// **'Edit tasks'**
  String get shareCanEdit;

  /// Permission of a share link to delete tasks
  ///
  /// In en, this message translates to:
  /// **'Delete tasks'**
  String get shareCanDelete;

  /// Chip of a share link without expiry date
  ///
  /// In en, this message translates to:
  /// **'Never expires'**
  String get shareNeverExpires;

  /// Chip of a share link with expiry date (the last day it works)
  ///
  /// In en, this message translates to:
  /// **'Expires after {date}'**
  String shareExpiresOn(String date);

  /// Chip of an expired share link (the last day it worked)
  ///
  /// In en, this message translates to:
  /// **'Expired after {date}'**
  String shareExpiredOn(String date);

  /// Tooltip of the expiry date chip of a share link
  ///
  /// In en, this message translates to:
  /// **'Expiry date'**
  String get shareExpiry;

  /// Tooltip of the button that removes the expiry date of a share link
  ///
  /// In en, this message translates to:
  /// **'Remove expiry date'**
  String get shareRemoveExpiry;

  /// Dialog text when the user of a share link tries to change a task
  ///
  /// In en, this message translates to:
  /// **'This link does not allow changing tasks.'**
  String get shareNoEditPermission;

  /// Dialog text when the user of a share link tries to add a task
  ///
  /// In en, this message translates to:
  /// **'This link does not allow adding tasks.'**
  String get shareNoCreatePermission;

  /// Snack bar when changes of a share link could not be uploaded
  ///
  /// In en, this message translates to:
  /// **'Your changes could not be saved. Check your connection.'**
  String get shareChangesNotSaved;

  /// Snack bar when the server refused changes made through a share link
  ///
  /// In en, this message translates to:
  /// **'Some of your changes were reverted because this link does not allow them.'**
  String get shareChangeRefused;

  /// Shown when the tasks of a share link could not be loaded
  ///
  /// In en, this message translates to:
  /// **'The link could not be opened. Check your connection.'**
  String get shareCouldNotLoad;

  /// Tooltip of the button that loads the data again
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get reload;

  /// Server error message for an unknown share link
  ///
  /// In en, this message translates to:
  /// **'This link does not exist (anymore).'**
  String get shareNotFound;

  /// Server error message for an expired share link
  ///
  /// In en, this message translates to:
  /// **'This link has expired.'**
  String get shareExpired;

  /// Server error message when a project to share is not on the server
  ///
  /// In en, this message translates to:
  /// **'The project could not be found on the server. Please sync it first.'**
  String get projectNotFound;

  /// Server error message when a task to share is not on the server
  ///
  /// In en, this message translates to:
  /// **'The task could not be found on the server. Please sync it first.'**
  String get taskNotFound;

  /// Server error message for invalid values of a share link
  ///
  /// In en, this message translates to:
  /// **'The link could not be saved.'**
  String get invalidShare;

  /// Server error message for invalid task values sent through a share link
  ///
  /// In en, this message translates to:
  /// **'The task could not be saved.'**
  String get invalidTask;

  /// Heading of the list of breaks of a recording, and column of break times in timesheets
  ///
  /// In en, this message translates to:
  /// **'Breaks'**
  String get breaks;

  /// Button adding a break to a recording
  ///
  /// In en, this message translates to:
  /// **'Add break'**
  String get addBreak;

  /// Tooltip of the button deleting a break of a recording
  ///
  /// In en, this message translates to:
  /// **'Delete break'**
  String get deleteBreak;

  /// Shown in the recording dialog when a recording has no breaks
  ///
  /// In en, this message translates to:
  /// **'No breaks'**
  String get noBreaks;

  /// Validation message when a break lies outside of its recording
  ///
  /// In en, this message translates to:
  /// **'Breaks must lie between the start and the end of the recording.'**
  String get breakMustBeWithinRecording;

  /// Validation message when a break of a running recording ends after now
  ///
  /// In en, this message translates to:
  /// **'Breaks must not end in the future.'**
  String get breakMustNotBeInFuture;

  /// Heading of the project option that adds breaks to long recordings
  ///
  /// In en, this message translates to:
  /// **'Automatic break'**
  String get autoBreak;

  /// Explanation of the automatic break option of a project
  ///
  /// In en, this message translates to:
  /// **'When a recording exceeds the time, a break is added where the time was reached (unless it already has enough breaks).'**
  String get autoBreakExplanation;

  /// Label of the recorded hours after which a break is added automatically
  ///
  /// In en, this message translates to:
  /// **'After'**
  String get autoBreakAfterHours;

  /// Label of the length of the automatically added break
  ///
  /// In en, this message translates to:
  /// **'Break'**
  String get autoBreakDurationMinutes;

  /// Description of a TextFormField that holds a number in hours
  ///
  /// In en, this message translates to:
  /// **'in hours'**
  String get inHours;

  /// Description of a TextFormField that holds a number in hours
  ///
  /// In en, this message translates to:
  /// **'in minutes'**
  String get inMinutes;

  /// Validation message for fields that need a positive number
  ///
  /// In en, this message translates to:
  /// **'Enter a number greater than 0'**
  String get invalidPositiveNumber;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
