import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late int projId;

  setUp(() async {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);

    projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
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
        title: 'Project Planning',
        date: now,
        startTime: start,
        endTime: end,
        recurrence: recurrenceDaily,
        color: Colors.blue,
        projectId: projId,
      );

      final all = await database.timeblockDao.getAllTimeblocks();
      expect(all.length, 1);
      final block = all.first;
      expect(block.id, id);
      expect(block.title, 'Project Planning');
      expect(block.date, normalizeDate(now));
      expect(block.startTime, start);
      expect(block.endTime, end);
      expect(block.recurrence, recurrenceDaily);
      expect(block.color.toARGB32(), Colors.blue.toARGB32());
    });

    test('can update a timeblock', () async {
      final id = await database.timeblockDao.addTimeblock(
        title: 'Initial Title',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 9, 0),
        endTime: DateTime(2026, 8, 20, 10, 0),
        recurrence: recurrenceNone,
        color: Colors.blue,
        projectId: projId,
      );

      final original = (await database.timeblockDao.getAllTimeblocks()).first;
      final updated = original.copyWith(
        title: 'Updated Title',
        recurrence: recurrenceWeekly,
      );

      final success = await database.timeblockDao.updateTimeblock(updated);
      expect(success, isTrue);

      final fetched = (await database.timeblockDao.getAllTimeblocks()).first;
      expect(fetched.id, id);
      expect(fetched.title, 'Updated Title');
      expect(fetched.recurrence, 'weekly');
    });

    test('can delete a timeblock', () async {
      final id = await database.timeblockDao.addTimeblock(
        title: 'To Be Deleted',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 14, 0),
        endTime: DateTime(2026, 8, 20, 15, 0),
        recurrence: recurrenceNone,
        color: Colors.blue,
        projectId: projId,
      );

      expect((await database.timeblockDao.getAllTimeblocks()).length, 1);

      final count = await database.timeblockDao.deleteEntry(id);
      expect(count, 1);
      expect((await database.timeblockDao.getAllTimeblocks()), isEmpty);
      final deletions = await database.select(database.deletions).get();
      expect(deletions.length, 1);
      expect(deletions.first.table, 'timeblocks');
    });

    test('can create and fetch timeblocks with overrideFor and overrideDeletion', () async {
      final baseId = await database.timeblockDao.addTimeblock(
        title: 'Daily Meeting',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 10, 0),
        endTime: DateTime(2026, 8, 20, 11, 0),
        recurrence: recurrenceDaily,
        color: Colors.blue,
        projectId: projId,
      );
      final timeblock = (await database.timeblockDao.getTimeblock(baseId))!;

      final overrideId = await database.timeblockDao.addTimeblock(
        title: 'Daily Meeting Exception',
        date: DateTime(2026, 8, 21),
        startTime: DateTime(2026, 8, 21, 10, 30),
        endTime: DateTime(2026, 8, 21, 11, 30),
        recurrence: recurrenceNone,
        color: Colors.red,
        projectId: projId,
        overrideFor: timeblock.syncIdHash,
        overrideDeletion: false,
      );

      final deletionOverrideId = await database.timeblockDao.addTimeblock(
        title: 'Daily Meeting',
        date: DateTime(2026, 8, 22),
        startTime: DateTime(2026, 8, 22, 10, 0),
        endTime: DateTime(2026, 8, 22, 11, 0),
        recurrence: recurrenceNone,
        color: Colors.blue,
        projectId: projId,
        overrideFor: timeblock.syncIdHash,
        overrideDeletion: true,
      );

      final all = await database.timeblockDao.getAllTimeblocks();
      expect(all.length, 3);

      final base = all.firstWhere((t) => t.id == baseId);
      expect(base.overrideFor, isNull);
      expect(base.overrideDeletion, isFalse);

      final override = all.firstWhere((t) => t.id == overrideId);
      expect(override.overrideFor, timeblock.syncIdHash);
      expect(override.overrideDeletion, isFalse);
      expect(override.recurrence, recurrenceNone);

      final deletionOverride = all.firstWhere((t) => t.id == deletionOverrideId);
      expect(deletionOverride.overrideFor, timeblock.syncIdHash);
      expect(deletionOverride.overrideDeletion, isTrue);
      expect(deletionOverride.recurrence, recurrenceNone);
    });

    test('selectTimeblocksForDay respects endRecurrence', () async {
      Future<int> add(String recurrence, DateTime? endRecurrence) {
        return database.timeblockDao.addTimeblock(
          title: '$recurrence $endRecurrence',
          date: DateTime(2026, 9, 1), // Tuesday
          startTime: DateTime(2026, 9, 1, 9, 0),
          endTime: DateTime(2026, 9, 1, 10, 0),
          recurrence: recurrence,
          endRecurrence: endRecurrence,
          color: Colors.blue,
          projectId: projId,
        );
      }

      final dailyLimited = await add(recurrenceDaily, DateTime(2026, 9, 15, 13, 30));
      final dailyEndless = await add(recurrenceDaily, null);
      final weeklyLimited = await add(recurrenceWeekly, DateTime(2026, 9, 15));

      Future<Set<int>> idsFor(DateTime day) async {
        final blocks = await database.timeblockDao.selectTimeblocksForDay(normalizeDate(day)).get();
        return blocks.map((b) => b.id).toSet();
      }

      expect((await database.timeblockDao.getTimeblock(dailyLimited))!.endRecurrence, DateTime(2026, 9, 15));
      expect(await idsFor(DateTime(2026, 8, 25)), isEmpty);
      expect(await idsFor(DateTime(2026, 9, 14)), {dailyLimited, dailyEndless});
      expect(await idsFor(DateTime(2026, 9, 15)), {dailyLimited, dailyEndless, weeklyLimited});
      expect(await idsFor(DateTime(2026, 9, 16)), {dailyEndless});
      expect(await idsFor(DateTime(2026, 9, 22)), {dailyEndless});
    });
  });
}
