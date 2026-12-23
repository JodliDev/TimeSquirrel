import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/timeblock/timeblock_dao.dart';
import 'package:time_squirrel_client/methods.dart';

import 'helpers/test_database.dart';

void main() {
  test('timeblocksByDay finds the same timeblocks as the query for each day', () async {
    final db = createTestDatabase();
    final project = await addTestProject(db);
    final otherProject = await addTestProject(db, name: 'Other');

    Future<void> add(DateTime date, String recurrence, int hour, {DateTime? until, String? overrideFor, String? projectId}) =>
        db.timeblockDao.addTimeblock(
          description: '$recurrence $hour',
          date: date,
          startTime: TimeOfDay(hour: hour, minute: 0),
          endTime: TimeOfDay(hour: hour + 1, minute: 0),
          recurrence: recurrence,
          endRecurrence: until,
          overrideFor: overrideFor,
          projectHashId: projectId ?? project,
        );
    await add(DateTime(2026, 1, 31), recurrenceMonthly, 12);
    await add(DateTime(2026, 2, 3), recurrenceWeekly, 11);
    await add(DateTime(2026, 2, 20), recurrenceDaily, 10, until: DateTime(2026, 3, 5));
    await add(DateTime(2026, 3, 1), recurrenceNone, 9);
    await add(DateTime(2026, 3, 29), recurrenceNone, 8);
    await add(DateTime(2026, 4, 2), recurrenceDaily, 7);
    final weekly = (await db.timeblockDao.getAllTimeblocks()).firstWhere((block) => block.recurrence == recurrenceWeekly);
    await add(DateTime(2026, 3, 10), recurrenceNone, 13, overrideFor: weekly.syncIdHash);
    await db.timeblockDao.addExceptionDate(weekly, DateTime(2026, 3, 17));
    // Also adds an exception to the recurring timeblock
    await add(DateTime(2026, 3, 24), recurrenceNone, 14, overrideFor: weekly.syncIdHash, projectId: otherProject);

    final firstDay = DateTime(2026, 2, 15);
    final byDay = timeblocksByDay(await db.timeblockDao.getAllTimeblocks(), firstDay, 60);
    expect(byDay.keys, [for (var offset = 0; offset < 60; offset++) addDays(firstDay, offset)]);
    for (final MapEntry(key: day, value: blocks) in byDay.entries) {
      final queried = filterOverriddenTimeblocks(await db.timeblockDao.selectTimeblocksForDay(day).get(), day);
      expect(blocks.map((block) => block.id), queried.map((block) => block.id), reason: '$day');
    }
    expect(byDay.values.expand((blocks) => blocks).length, greaterThan(30));
  });
}
