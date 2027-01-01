import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';

/// A reminder that is shown as a notification by the platform specific code:
/// - iOS: scheduled together with the floating notifications, see `ios_floating_notification.dart`
///   (iOS only keeps a limited number of scheduled notifications)
/// - Android: scheduled by `android_floating_notification.dart`
/// - Desktop platforms and web: shown by a timer while the app is running, see `in_app_task_reminders.dart`
abstract class Reminder {
  const Reminder();

  DateTime get time;

  Project? get project;

  /// Identifies the notification. Changes whenever its time or content changes, so the notification is rescheduled
  String get key;

  String get title;

  String? body(AppLocalizations l10n);
}

/// 32 bit FNV-1a hash of [text] (String.hashCode is not guaranteed to stay the same between app starts)
int hashReminderContent(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return hash;
}
