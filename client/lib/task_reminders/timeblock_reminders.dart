import 'package:intl/intl.dart';

import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../floating_notification/floating_notification_provider.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import 'reminder.dart';
import 'task_reminders.dart';

/// Reminders at the start of timeblocks ([Timeblock.hasReminder]).
///
/// Like tasks, team timeblocks have no reminders (they are shared with all members).

/// Prefix of the keys of reminder notifications (also their payload)
const _keyPrefix = 'timeblock';

/// How many days the occurrences of timeblocks are listed ahead
const maxTimeblockDaysToLookAhead = 60;

extension TimeblockReminderOption on Timeblock {
  /// Whether a reminder is shown when this timeblock starts
  bool get showsReminder => hasReminder && !isTeam;
}

/// The reminder of an occurrence of a timeblock
class TimeblockReminder extends Reminder {
  /// The occurrence (its [FloatingNotificationState.timeblock] is never null)
  final FloatingNotificationState occurrence;

  const TimeblockReminder(this.occurrence);

  Timeblock get timeblock => occurrence.timeblock!;

  @override
  DateTime get time => occurrence.getStartDate();

  DateTime get endTime => occurrence.getEndDate()!;

  @override
  Project get project => occurrence.project;

  @override
  String get key => _keyStart + hashReminderContent([title, _content].join('\n')).toString();

  /// The part of [key] that identifies the occurrence (everything but the hash of the content)
  String get _keyStart => '$_keyPrefix|${timeblock.syncIdHash}|${time.millisecondsSinceEpoch}|';

  @override
  String get title => project.name;

  @override
  String? body(AppLocalizations l10n) => _content;

  /// The times and the description of the timeblock
  String get _content {
    final description = timeblock.description;
    final format = DateFormat.Hm();
    return [
      '${format.format(time)} – ${format.format(endTime)}',
      if (description != null && description.isNotEmpty) description,
    ].join(' · ');
  }
}

/// The occurrences of the timeblocks matching [where] that start after [now], the earliest first (at most [limit]).
/// Only looks [maxTimeblockDaysToLookAhead] days ahead, since timeblocks can recur indefinitely.
Future<List<FloatingNotificationState>> listUpcomingTimeblocks(
  AppDatabase db,
  DateTime now, {
  required int limit,
  required bool Function(Timeblock) where,
}) async {
  // All timeblocks are needed to find the overrides, which might not match [where] themselves
  final timeblocks = await db.timeblockDao.getAllTimeblocks();
  if (!timeblocks.any(where)) return const [];
  final projects = await _loadProjects(db);
  final today = normalizeDate(now);
  final upcoming = <FloatingNotificationState>[];
  for (var offset = 0; offset <= maxTimeblockDaysToLookAhead && upcoming.length < limit; offset++) {
    final day = addDays(today, offset);
    for (final timeblock in timeblocksByDay(timeblocks, day, 1)[day]!) {
      // The project can be missing while it is still being synced
      final project = projects[timeblock.projectHashId];
      if (project == null || !where(timeblock) || !combineDateAndTime(day, timeblock.startTime).isAfter(now)) continue;
      upcoming.add(FloatingNotificationState(day: day, project: project, timeblock: timeblock));
    }
  }
  return upcoming.length > limit ? upcoming.sublist(0, limit) : upcoming;
}

Future<List<TimeblockReminder>> listUpcomingTimeblockReminders(AppDatabase db, DateTime now, {required int limit}) async => [
  for (final occurrence in await listUpcomingTimeblocks(db, now, limit: limit, where: (block) => block.showsReminder))
    TimeblockReminder(occurrence),
];

/// The reminders of the timeblocks that are active at [now]: their notification might still be shown
Future<List<TimeblockReminder>> listActiveTimeblockReminders(AppDatabase db, DateTime now) async {
  final day = normalizeDate(now);
  final timeblocks = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
  final projects = await _loadProjects(db);
  return [
    for (final timeblock in timeblocks)
      if (projects[timeblock.projectHashId] case final project? when timeblock.showsReminder)
        if (TimeblockReminder(FloatingNotificationState(day: day, project: project, timeblock: timeblock)) case final reminder
            when !reminder.time.isAfter(now) && reminder.endTime.isAfter(now))
          reminder,
  ];
}

/// The keys of [scheduledKeys] whose timeblock is active: the notification might still be shown, so it must not be
/// cancelled until the timeblock ends or is deleted, or its start or reminder changes (like `listDueTaskReminderKeys`).
Future<List<String>> listActiveTimeblockReminderKeys(AppDatabase db, DateTime now, Iterable<String> scheduledKeys) async {
  final reminderKeys = scheduledKeys.where((key) => key.startsWith('$_keyPrefix|')).toList();
  if (reminderKeys.isEmpty) return const [];
  final active = {for (final reminder in await listActiveTimeblockReminders(db, now)) reminder._keyStart};
  return [
    for (final key in reminderKeys)
      if (active.contains(key.substring(0, key.lastIndexOf('|') + 1))) key,
  ];
}

/// The reminders of tasks and timeblocks after [now], the earliest first (at most [limit])
Future<List<Reminder>> listUpcomingReminders(AppDatabase db, DateTime now, {required int limit}) async {
  final reminders = <Reminder>[
    ...await listUpcomingTaskReminders(db, now, limit: limit),
    ...await listUpcomingTimeblockReminders(db, now, limit: limit),
  ]..sort((a, b) => a.time.compareTo(b.time));
  return reminders.length > limit ? reminders.sublist(0, limit) : reminders;
}

Future<Map<String, Project>> _loadProjects(AppDatabase db) async =>
    {for (final project in await db.projectDao.getAllProjects()) project.syncIdHash: project};
