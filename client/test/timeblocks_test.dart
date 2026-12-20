import 'package:clock/clock.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;
  late String projId;

  setUp(() async {
    database = createTestDatabase();
    projId = await addTestProject(database);
  });

  group('Drift Timeblocks Table Database CRUD', () {
    test('can insert and fetch a timeblock', () async {
      final now = DateTime(2026, 8, 20);
      final start = DateTime(2026, 8, 20, 10, 0);
      final end = DateTime(2026, 8, 20, 11, 30);

      final id = await database.timeblockDao.addTimeblock(
        description: 'Project Planning',
        date: now,
        startTime: TimeOfDay.fromDateTime(start),
        endTime: TimeOfDay.fromDateTime(end),
        recurrence: recurrenceDaily,
        projectHashId: projId,
      );

      final all = await database.timeblockDao.getAllTimeblocks();
      expect(all.length, 1);
      final block = all.first;
      expect(block.id, id);
      expect(block.description, 'Project Planning');
      expect(block.date, normalizeDate(now));
      expect(block.startTime, TimeOfDay.fromDateTime(start));
      expect(block.endTime, TimeOfDay.fromDateTime(end));
      expect(block.recurrence, recurrenceDaily);
    });

    test('can update a timeblock', () async {
      final id = await database.timeblockDao.addTimeblock(
        description: 'Initial Title',
        date: DateTime(2026, 8, 20),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 10, 0)),
        recurrence: recurrenceNone,
        projectHashId: projId,
      );

      final original = (await database.timeblockDao.getAllTimeblocks()).first;
      final updated = original.copyWith(
        description: Value('Updated Title'),
        recurrence: recurrenceWeekly,
      );

      final success = await database.timeblockDao.updateTimeblock(updated);
      expect(success, isTrue);

      final fetched = (await database.timeblockDao.getAllTimeblocks()).first;
      expect(fetched.id, id);
      expect(fetched.description, 'Updated Title');
      expect(fetched.recurrence, recurrenceWeekly);
    });

    test('can delete a timeblock', () async {
      final id = await database.timeblockDao.addTimeblock(
        description: 'To Be Deleted',
        date: DateTime(2026, 8, 20),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 14, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 15, 0)),
        recurrence: recurrenceNone,
        projectHashId: projId,
      );

      expect((await database.timeblockDao.getAllTimeblocks()).length, 1);

      final count = await database.timeblockDao.deleteEntry(id);
      expect(count, 1);
      expect((await database.timeblockDao.getAllTimeblocks()), isEmpty);
      final deletions = await database.select(database.deletions).get();
      expect(deletions.length, 1);
      expect(deletions.first.table, 'timeblocks');
    });

    test('deleting a timeblock deletes its overrides with deletion records', () async {
      final baseId = await database.timeblockDao.addTimeblock(
        description: 'Daily Meeting',
        date: DateTime(2026, 8, 20),
        startTime: const TimeOfDay(hour: 10, minute: 0),
        endTime: const TimeOfDay(hour: 11, minute: 0),
        recurrence: recurrenceDaily,
        projectHashId: projId,
      );
      final base = (await database.timeblockDao.getTimeblock(baseId))!;
      for (final day in [21, 22]) {
        await database.timeblockDao.addTimeblock(
          description: 'Daily Meeting',
          date: DateTime(2026, 8, day),
          startTime: const TimeOfDay(hour: 12, minute: 0),
          endTime: const TimeOfDay(hour: 13, minute: 0),
          recurrence: recurrenceNone,
          projectHashId: projId,
          overrideFor: base.syncIdHash,
        );
      }
      final syncIdHashes = (await database.timeblockDao.getAllTimeblocks()).map((t) => t.syncIdHash).toSet();

      final count = await database.timeblockDao.deleteEntry(baseId);
      expect(count, 3);
      expect(await database.timeblockDao.getAllTimeblocks(), isEmpty);
      final deletions = await database.select(database.deletions).get();
      expect(deletions.map((d) => d.syncIdHash).toSet(), syncIdHashes);
      expect(deletions.every((d) => d.table == 'timeblocks'), isTrue);
    });

    test('can create and fetch timeblocks with overrideFor and exceptionDates', () async {
      final baseId = await database.timeblockDao.addTimeblock(
        description: 'Daily Meeting',
        date: DateTime(2026, 8, 20),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 10, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 20, 11, 0)),
        recurrence: recurrenceDaily,
        projectHashId: projId,
      );
      final timeblock = (await database.timeblockDao.getTimeblock(baseId))!;

      final overrideId = await database.timeblockDao.addTimeblock(
        description: 'Daily Meeting Exception',
        date: DateTime(2026, 8, 21),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 21, 10, 30)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 8, 21, 11, 30)),
        recurrence: recurrenceNone,
        projectHashId: projId,
        overrideFor: timeblock.syncIdHash,
      );

      await database.timeblockDao.addExceptionDate(timeblock, DateTime(2026, 8, 22, 10, 0));

      final all = await database.timeblockDao.getAllTimeblocks();
      expect(all.length, 2);

      final base = all.firstWhere((t) => t.id == baseId);
      expect(base.overrideFor, isNull);
      expect(base.exceptionDates, [DateTime(2026, 8, 22)]);

      final override = all.firstWhere((t) => t.id == overrideId);
      expect(override.overrideFor, timeblock.syncIdHash);
      expect(override.exceptionDates, isEmpty);
      expect(override.recurrence, recurrenceNone);
    });

    test('overrides with a different project add their date to the exceptionDates of the recurring timeblock', () async {
      final otherProjId = await addTestProject(database, name: 'Other', color: const Color(0xFF00FF00));
      final baseId = await database.timeblockDao.addTimeblock(
        description: 'Daily Meeting',
        date: DateTime(2026, 8, 20),
        startTime: const TimeOfDay(hour: 10, minute: 0),
        endTime: const TimeOfDay(hour: 11, minute: 0),
        recurrence: recurrenceDaily,
        projectHashId: projId,
      );
      Future<Timeblock> base() async => (await database.timeblockDao.getTimeblock(baseId))!;

      final overrideId = await database.timeblockDao.addTimeblock(
        description: 'Other Meeting',
        date: DateTime(2026, 8, 21),
        startTime: const TimeOfDay(hour: 10, minute: 0),
        endTime: const TimeOfDay(hour: 11, minute: 0),
        recurrence: recurrenceNone,
        projectHashId: otherProjId,
        overrideFor: (await base()).syncIdHash,
      );
      expect((await base()).exceptionDates, [DateTime(2026, 8, 21)]);

      // Changing the override back to the project of the recurring timeblock removes the exception date
      final override = (await database.timeblockDao.getTimeblock(overrideId))!;
      await database.timeblockDao.updateTimeblock(override.copyWith(projectHashId: projId));
      expect((await base()).exceptionDates, isEmpty);

      // Changing the project of the recurring timeblock adds the exception date again
      await database.timeblockDao.updateTimeblock((await base()).copyWith(projectHashId: otherProjId));
      expect((await base()).exceptionDates, [DateTime(2026, 8, 21)]);
    });

    test('selectTimeblocksForDay respects endRecurrence', () async {
      Future<int> add(String recurrence, DateTime? endRecurrence) {
        return database.timeblockDao.addTimeblock(
          description: '$recurrence $endRecurrence',
          date: DateTime(2026, 9, 1), // Tuesday
          startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 9, 0)),
          endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 10, 0)),
          recurrence: recurrence,
          endRecurrence: endRecurrence,
          projectHashId: projId,
        );
      }

      final dailyLimited = await add(recurrenceDaily, DateTime(2026, 9, 15, 13, 30));
      final dailyEndless = await add(recurrenceDaily, null);
      final weeklyLimited = await add(recurrenceWeekly, DateTime(2026, 9, 15));
      final monthlyLimited = await add(recurrenceMonthly, DateTime(2026, 11, 1));

      Future<Set<int>> idsFor(DateTime day) async {
        final blocks = await database.timeblockDao.selectTimeblocksForDay(normalizeDate(day)).get();
        return blocks.map((b) => b.id).toSet();
      }

      expect((await database.timeblockDao.getTimeblock(dailyLimited))!.endRecurrence, DateTime(2026, 9, 15));
      expect(await idsFor(DateTime(2026, 8, 25)), isEmpty);
      expect(await idsFor(DateTime(2026, 9, 1)), {dailyLimited, dailyEndless, weeklyLimited, monthlyLimited});
      expect(await idsFor(DateTime(2026, 9, 14)), {dailyLimited, dailyEndless});
      expect(await idsFor(DateTime(2026, 9, 15)), {dailyLimited, dailyEndless, weeklyLimited});
      expect(await idsFor(DateTime(2026, 9, 16)), {dailyEndless});
      expect(await idsFor(DateTime(2026, 9, 22)), {dailyEndless});
      expect(await idsFor(DateTime(2026, 10, 1)), {dailyEndless, monthlyLimited});
      expect(await idsFor(DateTime(2026, 10, 6)), {dailyEndless});
      expect(await idsFor(DateTime(2026, 11, 1)), {dailyEndless, monthlyLimited});
      expect(await idsFor(DateTime(2026, 12, 1)), {dailyEndless});
    });
  });

  group('Moving recurring timeblocks with past occurrences', () {
    // Monday
    final today = DateTime(2026, 9, 14);

    Future<Timeblock> addRecurring({
      String recurrence = recurrenceDaily,
      DateTime? date,
      DateTime? endRecurrence,
    }) async {
      final id = await database.timeblockDao.addTimeblock(
        description: 'Standup',
        date: date ?? DateTime(2026, 9, 1), // Tuesday
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        recurrence: recurrence,
        endRecurrence: endRecurrence,
        projectHashId: projId,
      );
      return (await database.timeblockDao.getTimeblock(id))!;
    }

    Future<bool> update(Timeblock entry) {
      return withClock(Clock.fixed(DateTime(2026, 9, 14, 12)), () => database.timeblockDao.updateTimeblock(entry));
    }

    Future<List<Timeblock>> nonOverrides() async {
      final all = await database.timeblockDao.getAllTimeblocks();
      return all.where((t) => t.overrideFor == null).toList()..sort((a, b) => a.id.compareTo(b.id));
    }

    test('moving the time splits the timeblock at today', () async {
      final original = await addRecurring();
      await update(original.copyWith(
        startTime: const TimeOfDay(hour: 11, minute: 0),
        endTime: const TimeOfDay(hour: 12, minute: 0),
      ));

      final blocks = await nonOverrides();
      expect(blocks.length, 2);
      expect(blocks[0].id, original.id);
      expect(blocks[0].date, DateTime(2026, 9, 1));
      expect(blocks[0].startTime, const TimeOfDay(hour: 9, minute: 0));
      expect(blocks[0].endTime, const TimeOfDay(hour: 10, minute: 0));
      expect(blocks[0].endRecurrence, DateTime(2026, 9, 13));
      expect(blocks[1].date, today);
      expect(blocks[1].startTime, const TimeOfDay(hour: 11, minute: 0));
      expect(blocks[1].endTime, const TimeOfDay(hour: 12, minute: 0));
      expect(blocks[1].recurrence, recurrenceDaily);
      expect(blocks[1].endRecurrence, isNull);
      expect(blocks[1].description, 'Standup');
      expect(blocks[1].syncIdHash, isNot(original.syncIdHash));
      expect(blocks[1].needsUpload, isTrue);
    });

    test('a weekly timeblock moved to a past day starts on its next occurrence', () async {
      final original = await addRecurring(recurrence: recurrenceWeekly);
      // Wednesday
      await update(original.copyWith(date: DateTime(2026, 9, 2)));

      final blocks = await nonOverrides();
      expect(blocks.length, 2);
      expect(blocks[0].endRecurrence, DateTime(2026, 9, 13));
      expect(blocks[1].date, DateTime(2026, 9, 16));
    });

    test('a monthly timeblock starts on its next occurrence', () async {
      final original = await addRecurring(recurrence: recurrenceMonthly, date: DateTime(2026, 7, 31));
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks[1].date, DateTime(2026, 10, 31));
    });

    test('a timeblock moved to a future day starts on that day', () async {
      final original = await addRecurring();
      await update(original.copyWith(date: DateTime(2026, 9, 20)));

      final blocks = await nonOverrides();
      expect(blocks[0].endRecurrence, DateTime(2026, 9, 13));
      expect(blocks[1].date, DateTime(2026, 9, 20));
    });

    test('overrides and exception dates from today on are moved to the new timeblock', () async {
      final otherProjId = await addTestProject(database, name: 'Other', color: const Color(0xFF00FF00));
      var original = await addRecurring();
      for (final (day, project) in [(10, projId), (15, otherProjId)]) {
        await database.timeblockDao.addTimeblock(
          description: 'Override $day',
          date: DateTime(2026, 9, day),
          startTime: const TimeOfDay(hour: 13, minute: 0),
          endTime: const TimeOfDay(hour: 14, minute: 0),
          recurrence: recurrenceNone,
          projectHashId: project,
          overrideFor: original.syncIdHash,
        );
      }
      for (final day in [5, 20]) {
        original = (await database.timeblockDao.getTimeblock(original.id))!;
        await database.timeblockDao.addExceptionDate(original, DateTime(2026, 9, day));
      }
      original = (await database.timeblockDao.getTimeblock(original.id))!;
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks[0].exceptionDates, [DateTime(2026, 9, 5)]);
      expect(blocks[1].exceptionDates.toSet(), {DateTime(2026, 9, 15), DateTime(2026, 9, 20)});

      final overrides = (await database.timeblockDao.getAllTimeblocks()).where((t) => t.overrideFor != null).toList();
      expect(overrides.length, 2);
      expect(overrides.firstWhere((t) => t.description == 'Override 10').overrideFor, original.syncIdHash);
      final moved = overrides.firstWhere((t) => t.description == 'Override 15');
      expect(moved.overrideFor, blocks[1].syncIdHash);
      expect(moved.date, DateTime(2026, 9, 15));
      expect(moved.startTime, const TimeOfDay(hour: 13, minute: 0));

      final deletions = await database.select(database.deletions).get();
      expect(deletions.length, 1);
      // The copy gets its own syncIdHash, so the pending deletion of the old override can not delete it
      expect(moved.syncIdHash, isNot(deletions.single.syncIdHash));
    });

    test('is not split if the first day is today or later', () async {
      final original = await addRecurring(date: today);
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks.length, 1);
      expect(blocks[0].startTime, const TimeOfDay(hour: 8, minute: 0));
    });

    test('is not split if the recurrence ends today or earlier', () async {
      final original = await addRecurring(endRecurrence: today);
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks.length, 1);
      expect(blocks[0].startTime, const TimeOfDay(hour: 8, minute: 0));
    });

    test('is split if the recurrence ends tomorrow', () async {
      final original = await addRecurring(endRecurrence: DateTime(2026, 9, 15));
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks.length, 2);
      expect(blocks[1].date, today);
      expect(blocks[1].endRecurrence, DateTime(2026, 9, 15));
    });

    test('is moved as a whole if timeblocks can not be created in its team project', () async {
      projId = await addTestProject(database, name: 'Team', isTeam: true);
      await database.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(writeTimeblocks: true));
      final original = await addRecurring();
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks.length, 1);
      expect(blocks[0].id, original.id);
      expect(blocks[0].date, DateTime(2026, 9, 1));
      expect(blocks[0].startTime, const TimeOfDay(hour: 8, minute: 0));
      expect(blocks[0].endRecurrence, isNull);
    });

    test('is split in a team project if timeblocks can be created in it', () async {
      projId = await addTestProject(database, name: 'Team', isTeam: true);
      await database.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(createTimeblocks: true));
      final original = await addRecurring();
      await update(original.copyWith(startTime: const TimeOfDay(hour: 8, minute: 0)));

      final blocks = await nonOverrides();
      expect(blocks.length, 2);
      expect(blocks[1].isTeam, isTrue);
    });

    test('is not split if neither the day nor the times change', () async {
      final original = await addRecurring();
      await update(original.copyWith(description: const Value('Daily'), projectHashId: projId));

      final blocks = await nonOverrides();
      expect(blocks.length, 1);
      expect(blocks[0].description, 'Daily');
    });
  });

  group('Deleting recurring timeblocks with past occurrences', () {
    Future<Timeblock> addRecurring({DateTime? date, DateTime? endRecurrence, String recurrence = recurrenceDaily}) async {
      final id = await database.timeblockDao.addTimeblock(
        description: 'Standup',
        date: date ?? DateTime(2026, 9, 1),
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        recurrence: recurrence,
        endRecurrence: endRecurrence,
        projectHashId: projId,
      );
      return (await database.timeblockDao.getTimeblock(id))!;
    }

    // Today is 2026-09-14
    Future<void> delete(Timeblock entry) {
      return withClock(Clock.fixed(DateTime(2026, 9, 14, 12)), () => database.timeblockDao.deleteTimeblock(entry.id));
    }

    test('ends yesterday instead of being deleted', () async {
      var original = await addRecurring();
      for (final (day, overrideDay) in [(5, 10), (20, 15)]) {
        original = (await database.timeblockDao.getTimeblock(original.id))!;
        await database.timeblockDao.addExceptionDate(original, DateTime(2026, 9, day));
        await database.timeblockDao.addTimeblock(
          description: 'Override $overrideDay',
          date: DateTime(2026, 9, overrideDay),
          startTime: const TimeOfDay(hour: 13, minute: 0),
          endTime: const TimeOfDay(hour: 14, minute: 0),
          recurrence: recurrenceNone,
          projectHashId: projId,
          overrideFor: original.syncIdHash,
        );
      }
      original = (await database.timeblockDao.getTimeblock(original.id))!;
      await delete(original);

      final all = await database.timeblockDao.getAllTimeblocks();
      expect(all.length, 2);
      final block = all.firstWhere((t) => t.id == original.id);
      expect(block.date, DateTime(2026, 9, 1));
      expect(block.endRecurrence, DateTime(2026, 9, 13));
      expect(block.exceptionDates, [DateTime(2026, 9, 5)]);
      expect(block.needsUpload, isTrue);
      expect(all.firstWhere((t) => t.id != original.id).description, 'Override 10');

      final deletions = await database.select(database.deletions).get();
      expect(deletions.length, 1);
    });

    test('ends yesterday if the recurrence ends today', () async {
      final original = await addRecurring(endRecurrence: DateTime(2026, 9, 14));
      await delete(original);

      expect((await database.timeblockDao.getTimeblock(original.id))!.endRecurrence, DateTime(2026, 9, 13));
    });

    test('is deleted if the recurrence ended before today', () async {
      final original = await addRecurring(endRecurrence: DateTime(2026, 9, 13));
      await delete(original);

      expect(await database.timeblockDao.getAllTimeblocks(), isEmpty);
    });

    test('is deleted if its first day is today or later', () async {
      final original = await addRecurring(date: DateTime(2026, 9, 14));
      await delete(original);

      expect(await database.timeblockDao.getAllTimeblocks(), isEmpty);
    });

    test('is deleted if it is not recurring', () async {
      final original = await addRecurring(recurrence: recurrenceNone);
      await delete(original);

      expect(await database.timeblockDao.getAllTimeblocks(), isEmpty);
    });
  });
}
