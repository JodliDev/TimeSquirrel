import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalender/kalender.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/timeblock/timeblock_dao.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/statistics/statistics.dart';
import 'package:time_squirrel_client/widgets/calendar_event.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;

import 'helpers/test_database.dart';

const _workdays = {DateTime.monday, DateTime.tuesday, DateTime.wednesday, DateTime.thursday, DateTime.friday};

void main() {
  late AppDatabase db;
  late String project;
  // Monday
  final today = DateTime(2026, 9, 14);

  setUp(() async {
    db = createTestDatabase();
    project = await addTestProject(db);
  });

  Future<Timeblock> add({
    DateTime? date,
    Set<int>? weekdays = _workdays,
    String recurrence = recurrenceWeekly,
    DateTime? endRecurrence,
    String? overrideFor,
  }) async {
    final id = await db.timeblockDao.addTimeblock(
      description: 'Work',
      date: date ?? DateTime(2026, 9, 1), // Tuesday
      startTime: const TimeOfDay(hour: 9, minute: 0),
      endTime: const TimeOfDay(hour: 10, minute: 0),
      recurrence: recurrence,
      weekdays: weekdays,
      endRecurrence: endRecurrence,
      projectHashId: project,
      overrideFor: overrideFor,
    );
    return (await db.timeblockDao.getTimeblock(id))!;
  }

  Future<void> update(Timeblock entry) =>
      withClock(Clock.fixed(DateTime(2026, 9, 14, 12)), () => db.timeblockDao.updateTimeblock(entry));

  Future<List<Timeblock>> all({required bool overrides}) async =>
      (await db.timeblockDao.getAllTimeblocks()).where((block) => (block.overrideFor != null) == overrides).toList();

  test('weekdays are stored in order and the date is moved to the first of them', () async {
    final block = await add(date: DateTime(2026, 9, 5), weekdays: {DateTime.friday, DateTime.monday}); // Saturday
    expect(block.weekdays, 'MO,FR');
    expect(block.date, DateTime(2026, 9, 7));
    expect(parseWeekdays(block.weekdays), {DateTime.monday, DateTime.friday});
  });

  test('weekdays are not stored for a single day or other recurrences', () async {
    final single = await add(weekdays: {DateTime.thursday});
    expect(single.weekdays, isNull);
    expect(single.date, DateTime(2026, 9, 3));
    final daily = await add(recurrence: recurrenceDaily);
    expect(daily.weekdays, isNull);
    expect(daily.date, DateTime(2026, 9, 1));
  });

  test('the query, timeblocksByDay and the calendar find the same days', () async {
    var block = await add(weekdays: {DateTime.tuesday, DateTime.thursday, DateTime.sunday}, endRecurrence: DateTime(2026, 9, 27));
    await db.timeblockDao.addExceptionDate(block, DateTime(2026, 9, 10));
    await add(date: DateTime(2026, 9, 17), recurrence: recurrenceNone, overrideFor: block.syncIdHash);
    block = (await db.timeblockDao.getTimeblock(block.id))!;
    final blocks = await db.timeblockDao.getAllTimeblocks();
    final expected = [for (final day in [1, 3, 6, 8, 13, 15, 20, 22, 24, 27]) DateTime(2026, 9, day)];

    final firstDay = DateTime(2026, 8, 25);
    final byDay = timeblocksByDay(blocks, firstDay, 45);
    expect([for (final entry in byDay.entries) if (entry.value.any((b) => b.id == block.id)) entry.key], expected);

    final queried = <DateTime>[];
    for (final day in byDay.keys) {
      final result = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
      if (result.any((b) => b.id == block.id)) queried.add(day);
    }
    expect(queried, expected);

    final generated = <DateTime>[];
    final split = CalendarEventsController.splitOverrides(blocks);
    CalendarEventsController.generateOccurrencesForRange(
      split.timeblocks,
      split.overrides,
      KalenderDateTimeRange(start: firstDay, end: addDays(firstDay, 45)),
      (_, start, __, timeblock) {
        if (timeblock.id == block.id) generated.add(normalizeDate(start));
      },
    );
    expect(generated, expected);
  });

  test('statistics are the same as for one weekly timeblock per day', () async {
    final merged = await add();
    final separate = [
      for (final weekday in _workdays) await add(weekdays: {weekday}),
    ];
    Duration planned(List<Timeblock> blocks) => Statistics.compute(
      recordings: const [],
      timeblocks: blocks,
      from: DateTime(2026, 9),
      to: DateTime(2026, 10),
      now: DateTime(2026, 10),
    ).total.planned;
    expect(planned([merged]), const Duration(hours: 22));
    expect(planned(separate), planned([merged]));
  });

  test('changing the weekdays keeps the past and removes future overrides of removed days', () async {
    final block = await add();
    for (final day in [11, 17, 18]) { // Friday, Thursday, Friday
      await add(date: DateTime(2026, 9, day), recurrence: recurrenceNone, overrideFor: block.syncIdHash);
    }
    await update(block.copyWith(weekdays: const Value('MO,TU,WE,TH')));

    final blocks = await all(overrides: false);
    expect(blocks.map((b) => (b.date, b.endRecurrence, b.weekdays)), [
      (DateTime(2026, 9, 1), DateTime(2026, 9, 13), 'MO,TU,WE,TH,FR'),
      (today, null, 'MO,TU,WE,TH'),
    ]);
    expect((await all(overrides: true)).map((b) => (b.date, b.overrideFor)), [
      (DateTime(2026, 9, 11), block.syncIdHash),
      (DateTime(2026, 9, 17), blocks[1].syncIdHash),
    ]);
  });

  test('changing the weekdays of a timeblock without a past does not split it', () async {
    final block = await add(date: today);
    await add(date: DateTime(2026, 9, 18), recurrence: recurrenceNone, overrideFor: block.syncIdHash);
    await update(block.copyWith(weekdays: const Value('TU,WE')));

    final changed = (await all(overrides: false)).single;
    expect((changed.id, changed.date, changed.weekdays), (block.id, DateTime(2026, 9, 15), 'TU,WE'));
    expect(await all(overrides: true), isEmpty);
  });

  test('changing the kind of recurrence keeps the past', () async {
    final block = await add();
    await update(block.copyWith(recurrence: recurrenceDaily));

    final blocks = await all(overrides: false);
    expect(blocks.map((b) => (b.recurrence, b.weekdays)), [(recurrenceWeekly, 'MO,TU,WE,TH,FR'), (recurrenceDaily, null)]);
  });

  test('moving an occurrence only replaces its weekday', () async {
    final block = await add(date: today, weekdays: {DateTime.wednesday, DateTime.friday}); // Starts on the 16th
    final later = block.withMovedOccurrence(DateTime(2026, 9, 25), DateTime(2026, 9, 26));
    expect((later.date, later.weekdays), (DateTime(2026, 9, 16), 'WE,SA'));
    final earlier = block.withMovedOccurrence(DateTime(2026, 9, 16), DateTime(2026, 9, 14));
    expect((earlier.date, earlier.weekdays), (DateTime(2026, 9, 14), 'MO,FR'));
    // Without weekdays, the timeblock starts on the new day
    final single = await add(date: today, weekdays: null);
    expect(single.withMovedOccurrence(today, DateTime(2026, 9, 16)).date, DateTime(2026, 9, 16));
  });

  test('getFromJson accepts entries of older clients without weekdays', () async {
    final json = (await add()).toJson();
    expect((await db.timeblockDao.getFromJson({...json})).weekdays, 'MO,TU,WE,TH,FR');
    expect((await db.timeblockDao.getFromJson({...json}..remove('weekdays'))).weekdays, isNull);
  });
}
