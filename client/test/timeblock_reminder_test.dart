import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations_en.dart';
import 'package:time_squirrel_client/task_reminders/timeblock_reminders.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  /// A Thursday
  final now = DateTime(2026, 8, 20, 10, 30);

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<Timeblock> addBlock(
    String description,
    DateTime date,
    int startHour, {
    bool hasReminder = true,
    String recurrence = recurrenceNone,
    String? overrideFor,
  }) async {
    final id = await db.timeblockDao.addTimeblock(
      description: description,
      date: date,
      startTime: TimeOfDay(hour: startHour, minute: 0),
      endTime: TimeOfDay(hour: startHour + 1, minute: 0),
      recurrence: recurrence,
      projectHashId: projectHashId,
      overrideFor: overrideFor,
      hasReminder: hasReminder,
    );
    return (await db.timeblockDao.getTimeblock(id))!;
  }

  Future<List<TimeblockReminder>> upcoming({int limit = 100}) => listUpcomingTimeblockReminders(db, now, limit: limit);

  test('Only later timeblocks with a reminder that are not team timeblocks, the earliest first', () async {
    await addBlock('Tomorrow', DateTime(2026, 8, 21), 9);
    await addBlock('Today', now, 14);
    await addBlock('Active', now, 10);
    await addBlock('No reminder', now, 15, hasReminder: false);
    await addBlock('Team', now, 16);
    await db.customStatement("UPDATE timeblocks SET is_team = 1 WHERE description = 'Team'");

    final reminders = await upcoming();
    expect([for (final reminder in reminders) reminder.timeblock.description], ['Today', 'Tomorrow']);
    expect(reminders.first.time, DateTime(2026, 8, 20, 14));
    expect(reminders.first.title, 'Work');
    expect(reminders.first.body(AppLocalizationsEn()), '14:00 – 15:00 · Today');
    expect(await upcoming(limit: 1), hasLength(1));
  });

  test('Recurring timeblocks remind of every occurrence, except for excluded and overridden ones', () async {
    final block = await addBlock('Standup', DateTime(2026, 8, 1), 9, recurrence: recurrenceDaily);
    await addBlock('Without', DateTime(2026, 8, 22), 9, hasReminder: false, overrideFor: block.syncIdHash);
    await addBlock('Later', DateTime(2026, 8, 23), 12, overrideFor: block.syncIdHash);
    await db.timeblockDao.addExceptionDate((await db.timeblockDao.getTimeblock(block.id))!, DateTime(2026, 8, 24));

    expect([for (final reminder in await upcoming(limit: 3)) reminder.time],
        [DateTime(2026, 8, 21, 9), DateTime(2026, 8, 23, 12), DateTime(2026, 8, 25, 9)]);
    // Ends, although the timeblock recurs indefinitely
    expect((await upcoming()).last.time, DateTime(2026, 10, 19, 9));
  });

  test('The notification is kept while its timeblock is active, also if its content changes', () async {
    final block = await addBlock('Review', now, 14);
    final key = (await upcoming()).single.key;
    final start = DateTime(2026, 8, 20, 14);
    final keys = [key, 'task|hash|1|2'];
    expect(await listActiveTimeblockReminderKeys(db, now, keys), isEmpty);
    expect(await listActiveTimeblockReminderKeys(db, start, keys), [key]);
    expect(await listActiveTimeblockReminderKeys(db, DateTime(2026, 8, 20, 15), keys), isEmpty);

    await db.timeblockDao.updateTimeblock(block.copyWith(description: const Value('Renamed')));
    expect((await upcoming()).single.key, isNot(key));
    expect(await listActiveTimeblockReminderKeys(db, start, keys), [key]);

    await db.timeblockDao.updateTimeblock(block.copyWith(hasReminder: false));
    expect(await listActiveTimeblockReminderKeys(db, start, keys), isEmpty);
  });

  test('Are listed together with the reminders of tasks', () async {
    await addBlock('Block', now, 14);
    await addBlock('Block 2', now, 16);
    await db.taskDao.addTask(title: 'Task', reminderDate: DateTime(2026, 8, 20, 15), projectHashId: projectHashId);
    expect([for (final reminder in await listUpcomingReminders(db, now, limit: 2)) reminder.title], ['Work', 'Task']);
  });

  test('Timeblocks from older clients have no reminder', () async {
    final json = await db.timeblockDao.mapToJson(await addBlock('Block', now, 14));
    expect(json['hasReminder'], isTrue);
    json.remove('hasReminder');
    expect((await db.timeblockDao.getFromJson(json)).hasReminder, isFalse);
  });
}
