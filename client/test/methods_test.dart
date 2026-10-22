import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/methods.dart';

void main() {
  group('clampToSingleDay', () {
    test('keeps ranges within a single day unchanged', () {
      final start = DateTime(2026, 5, 10, 9, 0);
      final end = DateTime(2026, 5, 10, 10, 0);
      final result = clampToSingleDay(start, end);
      expect(result.start, start);
      expect(result.end, end);
    });

    test('clamps end to the end of the start day', () {
      final start = DateTime(2026, 5, 10, 23, 0);
      final end = DateTime(2026, 5, 11, 1, 0);
      final result = clampToSingleDay(start, end);
      expect(result.start, start);
      expect(result.end, DateTime(2026, 5, 10, 23, 59));
    });

    test('clamps start to the beginning of the end day when keepEndDay is set', () {
      final start = DateTime(2026, 5, 9, 22, 0);
      final end = DateTime(2026, 5, 10, 2, 0);
      final result = clampToSingleDay(start, end, keepEndDay: true);
      expect(result.start, DateTime(2026, 5, 10));
      expect(result.end, end);
    });
  });

  group('filterTimeblocksForDay', () {
    final recurringBlock = Timeblock(
      id: 1,
      title: 'Daily Standup',
      date: DateTime(2026, 10, 1),
      startTime: DateTime(2026, 10, 1, 9, 0),
      endTime: DateTime(2026, 10, 1, 9, 30),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: 1,
      lastChange: DateTime(2026, 10, 1),
      syncIdHash: 'sync-daily-1',
      overrideDeletion: false,
    );

    final overrideBlock = Timeblock(
      id: 2,
      title: 'Daily Standup (Exception)',
      date: DateTime(2026, 10, 5),
      startTime: DateTime(2026, 10, 5, 10, 0),
      endTime: DateTime(2026, 10, 5, 10, 30),
      recurrence: recurrenceNone,
      color: Colors.green,
      projectId: 1,
      lastChange: DateTime(2026, 10, 5),
      syncIdHash: 'sync-override-2',
      overrideFor: 'sync-daily-1',
      overrideDeletion: false,
    );

    final deletionOverrideBlock = Timeblock(
      id: 3,
      title: 'Daily Standup',
      date: DateTime(2026, 10, 6),
      startTime: DateTime(2026, 10, 6, 9, 0),
      endTime: DateTime(2026, 10, 6, 9, 30),
      recurrence: recurrenceNone,
      color: Colors.blue,
      projectId: 1,
      lastChange: DateTime(2026, 10, 6),
      syncIdHash: 'sync-deletion-3',
      overrideFor: 'sync-daily-1',
      overrideDeletion: true,
    );

    test('replaces recurring block with override on override date', () {
      final input = [recurringBlock, overrideBlock];
      final filtered = filterTimeblocksForDay(input, DateTime(2026, 10, 5));
      expect(filtered.length, 1);
      expect(filtered.first.id, 2);
      expect(filtered.first.title, 'Daily Standup (Exception)');
    });

    test('removes recurring block and deletion override on deletion override date', () {
      final input = [recurringBlock, deletionOverrideBlock];
      final filtered = filterTimeblocksForDay(input, DateTime(2026, 10, 6));
      expect(filtered, isEmpty);
    });

    test('keeps recurring block on days without override', () {
      final input = [recurringBlock, overrideBlock];
      final filtered = filterTimeblocksForDay(input, DateTime(2026, 10, 4));
      expect(filtered.length, 1);
      expect(filtered.first.id, 1);
    });
  });
}
