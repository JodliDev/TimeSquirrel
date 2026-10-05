import 'package:client/constants.dart';
import 'package:client/database/database.dart';
import 'package:client/providers/timeblocks_provider.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;
  late TimeblocksNotifier notifier;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
    notifier = TimeblocksNotifier(database);
  });

  tearDown(() => database.close());

  group('Drift Timeblocks Table Database CRUD', () {
    test('can insert and fetch a timeblock', () async {
      final now = DateTime(2026, 8, 20);
      final start = DateTime(2026, 8, 20, 10, 0);
      final end = DateTime(2026, 8, 20, 11, 30);

      final id = await notifier.addTimeblock(
        title: 'Project Planning',
        date: now,
        startTime: start,
        endTime: end,
        recurrence: recurrenceDaily,
        color: Colors.blue,
      );

      final all = await database.getAllTimeblocks();
      expect(all.length, 1);
      final block = all.first;
      expect(block.id, id);
      expect(block.title, 'Project Planning');
      expect(block.date, normalizeDate(now));
      expect(block.startTime, start);
      expect(block.endTime, end);
      expect(block.recurrence, recurrenceDaily);
      expect(block.color?.toARGB32(), Colors.blue.toARGB32());
    });

    test('can update a timeblock', () async {
      final id = await notifier.addTimeblock(
        title: 'Initial Title',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 9, 0),
        endTime: DateTime(2026, 8, 20, 10, 0),
        recurrence: null,
      );

      final original = (await database.getAllTimeblocks()).first;
      final updated = original.copyWith(
        title: 'Updated Title',
        recurrence: const Value(recurrenceWeekly),
      );

      final success = await notifier.updateTimeblock(updated);
      expect(success, isTrue);

      final fetched = (await database.getAllTimeblocks()).first;
      expect(fetched.id, id);
      expect(fetched.title, 'Updated Title');
      expect(fetched.recurrence, 'weekly');
    });

    test('can delete a timeblock', () async {
      final id = await notifier.addTimeblock(
        title: 'To Be Deleted',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 14, 0),
        endTime: DateTime(2026, 8, 20, 15, 0),
      );

      expect((await database.getAllTimeblocks()).length, 1);

      final count = await notifier.deleteTimeblock(id);
      expect(count, 1);
      expect((await database.getAllTimeblocks()), isEmpty);
    });

    test('can move a timeblock (drag and drop operation)', () async {
      final id = await notifier.addTimeblock(
        title: 'Draggable Task',
        date: DateTime(2026, 8, 20),
        startTime: DateTime(2026, 8, 20, 9, 0),
        endTime: DateTime(2026, 8, 20, 10, 30), // 1.5 hour duration
      );

      final original = (await database.getAllTimeblocks()).first;

      // Move to next day at 14:00
      final newDate = DateTime(2026, 8, 21);
      await notifier.moveTimeblock(
        block: original,
        newDate: newDate,
        newHour: 14,
        newMinute: 15,
      );

      final moved = (await database.getAllTimeblocks()).first;
      expect(moved.id, id);
      expect(moved.date, DateTime(2026, 8, 21));
      expect(moved.startTime, DateTime(2026, 8, 21, 14, 15));
      expect(moved.endTime, DateTime(2026, 8, 21, 15, 45)); // Duration preserved
    });
  });
}
