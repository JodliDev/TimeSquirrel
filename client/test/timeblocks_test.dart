import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late String projId;

  /// Inserts a project and returns its syncIdHash
  Future<String> insertProject(ProjectsCompanion project) async =>
      (await database.projectDao.getProjectById(await database.projectDao.insertProject(project)))!.syncIdHash;

  setUp(() async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);

    projId = await insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
  });

  tearDown(() => database.close());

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
      final otherProjId = await insertProject(
        ProjectsCompanion.insert(name: 'Other', color: const Color(0xFF00FF00)),
      );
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
}
