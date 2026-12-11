import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/statistics/statistics.dart';
import 'package:time_squirrel_client/widgets/calendar_event.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';
import 'package:kalender/kalender.dart';

void main() {
  group('Lazy Recurrence Generator', () {
    List<StatEvent> createEvents(List<Timeblock> blocks, Map<String, List<Timeblock>> overrides, KalenderDateTimeRange inRange) {
      final events = <StatEvent>[];
      CalendarEventsController.generateOccurrencesForRange(
          blocks,
          overrides,
          inRange,
              (eventId, start, end, timeblock) {
            events.add(StatEvent(start, end, timeblock));
          }
      );
      return events;
    }
    test('Non-repeating timeblock generates occurrence only on its date within range', () {
      final block = Timeblock(
        id: 1,
        description: 'One-off meeting',
        date: DateTime(2026, 9, 9),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 10, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 11, 0)),
        recurrence: recurrenceNone,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 9),
        syncIdHash: 'sync-1',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      final inRange = KalenderDateTimeRange(
        start: DateTime(2026, 9, 8),
        end: DateTime(2026, 9, 11),
      );
      final events = createEvents([block], {}, inRange);

      expect(events.length, 1);
      expect(events.first.timeblock.id, 1);
      expect(events.first.start.toLocal(), DateTime(2026, 9, 9, 10, 0));
      expect(events.first.end.toLocal(), DateTime(2026, 9, 9, 11, 0));

      final outOfRange = KalenderDateTimeRange(
        start: DateTime(2026, 9, 10),
        end: DateTime(2026, 9, 15),
      );
      final eventsOutOfRange = createEvents([block], {}, outOfRange);
      expect(eventsOutOfRange, isEmpty);
    });

    test('Daily recurring timeblock generates occurrences for all days within range on/after start date', () {
      final block = Timeblock(
        id: 2,
        description: 'Daily Standup',
        date: DateTime(2026, 9, 9),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 9, 30)),
        recurrence: recurrenceDaily,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 9),
        syncIdHash: 'sync-2',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      // Range before start date
      final beforeRange = KalenderDateTimeRange(
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 9, 8, 23, 59),
      );
      expect(createEvents([block], {}, beforeRange), isEmpty);

      // Range spanning start date and subsequent days (5 days: Sept 9 to Sept 13)
      final activeRange = KalenderDateTimeRange(
        start: DateTime(2026, 9, 7),
        end: DateTime(2026, 9, 14),
      );
      final events = createEvents([block], {}, activeRange);

      // Should occur on 9, 10, 11, 12, 13
      expect(events.length, 5);
      expect(events.map((e) => e.start.day).toList(), [9, 10, 11, 12, 13]);
      for (final event in events) {
        expect(event.start.toLocal().hour, 9);
        expect(event.start.toLocal().minute, 0);
        expect(event.end.toLocal().hour, 9);
        expect(event.end.toLocal().minute, 30);
      }
    });

    test('Weekly recurring timeblock generates occurrences only on matching weekdays', () {
      // 2026-09-09 is a Wednesday (weekday 3)
      final block = Timeblock(
        id: 3,
        description: 'Weekly Sync',
        date: DateTime(2026, 9, 9),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 14, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 9, 15, 0)),
        recurrence: recurrenceWeekly,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 9),
        syncIdHash: 'sync-3',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      // Range covering 3 weeks (Sept 1 to Sept 30)
      final range = KalenderDateTimeRange(
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 9, 30),
      );
      final events = createEvents([block], {}, range);

      // Wednesdays on or after Sept 9 in Sept 2026: Sept 9, Sept 16, Sept 23
      expect(events.length, 3);
      expect(events.map((e) => e.start.day).toList(), [9, 16, 23]);
      for (final event in events) {
        expect(event.start.weekday, DateTime.wednesday);
        expect(event.start.toLocal().hour, 14);
        expect(event.end.toLocal().hour, 15);
      }
    });

    test('Recurring timeblock with override is not repeated on override date, and modified block is shown', () {
      final recurringBlock = Timeblock(
        id: 10,
        description: 'Daily Meeting',
        date: DateTime(2026, 9, 1),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 10, 0)),
        recurrence: recurrenceDaily,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 1),
        syncIdHash: 'sync-daily-10',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      final overrideBlock = Timeblock(
        id: 11,
        description: 'Daily Meeting (Rescheduled)',
        date: DateTime(2026, 9, 3),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 3, 11, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 3, 12, 0)),
        recurrence: recurrenceNone,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 3),
        syncIdHash: 'sync-override-11',
        isTeam: false,
        needsUpload: false,
        overrideFor: 'sync-daily-10',
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      final range = KalenderDateTimeRange(
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 9, 5),
      );

      final events = createEvents([recurringBlock, overrideBlock], {'sync-daily-10' : [overrideBlock]}, range);

      // Total days Sept 1, 2, 3, 4 -> 4 occurrences
      expect(events.length, 4);

      // On Sept 3, only the overrideBlock should exist
      final sept3Events = events.where((e) => e.start.day == 3).toList();
      expect(sept3Events.length, 1);
      expect(sept3Events.first.timeblock.id, 11);
      expect(sept3Events.first.timeblock.description, 'Daily Meeting (Rescheduled)');
      expect(sept3Events.first.start.toLocal().hour, 11);

      // Other days (Sept 1, 2, 4) should have recurringBlock (id: 10)
      final otherEvents = events.where((e) => e.start.day != 3).toList();
      expect(otherEvents.length, 3);
      for (final e in otherEvents) {
        expect(e.timeblock.id, 10);
        expect(e.start.toLocal().hour, 9);
      }
    });

    test('Recurring timeblock displays nothing on its exception dates', () {
      final recurringBlock = Timeblock(
        id: 20,
        description: 'Daily Meeting',
        date: DateTime(2026, 9, 1),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 10, 0)),
        recurrence: recurrenceDaily,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 1),
        syncIdHash: 'sync-daily-20',
        isTeam: false,
        needsUpload: false,
        exceptionDates: [DateTime(2026, 9, 3)],
        hasFloatingNotification: false,
      );

      final range = KalenderDateTimeRange(
        start: DateTime(2026, 9, 1),
        end: DateTime(2026, 9, 5),
      );

      final events = createEvents([recurringBlock], {}, range);

      // Sept 1, 2, 4 (Sept 3 is completely omitted)
      expect(events.length, 3);
      expect(events.map((e) => e.start.day).toList(), [1, 2, 4]);
      expect(events.any((e) => e.start.day == 3), isFalse);
    });

    test('Monthly recurring timeblock occurs on the same day of the month and skips months without it', () {
      final block = Timeblock(
        id: 40,
        description: 'Monthly report',
        date: DateTime(2026, 1, 31),
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 1, 31, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 1, 31, 10, 0)),
        recurrence: recurrenceMonthly,
        projectHashId: 'p0',
        lastChange: DateTime(2026, 1, 31),
        syncIdHash: 'sync-monthly',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      final range = KalenderDateTimeRange(
        start: DateTime(2026, 1, 1),
        end: DateTime(2026, 6, 1),
      );
      final events = createEvents([block], {}, range);

      // February, April and June have no 31st
      expect(events.map((e) => (e.start.month, e.start.day)).toList(), [(1, 31), (3, 31), (5, 31)]);
      for (final event in events) {
        expect(event.start.toLocal().hour, 9);
      }
    });

    test('Recurring timeblocks stop generating occurrences after endRecurrence', () {
      Timeblock buildBlock(String recurrence) => Timeblock(
        id: 30,
        description: 'Limited',
        date: DateTime(2026, 9, 1), // Tuesday
        startTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 9, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(2026, 9, 1, 10, 0)),
        recurrence: recurrence,
        endRecurrence: DateTime(2026, 9, 15),
        projectHashId: 'p0',
        lastChange: DateTime(2026, 9, 1),
        syncIdHash: 'sync-limited-$recurrence',
        isTeam: false,
        needsUpload: false,
        exceptionDates: const [],
        hasFloatingNotification: false,
      );

      final range = KalenderDateTimeRange(
        start: DateTime(2026, 9, 13),
        end: DateTime(2026, 9, 24),
      );

      final daily = createEvents([buildBlock(recurrenceDaily)], {}, range);
      expect(daily.map((e) => e.start.day).toList(), [13, 14, 15]);

      final weekly = createEvents([buildBlock(recurrenceWeekly)], {}, range);
      expect(weekly.map((e) => e.start.day).toList(), [15]);

      final afterEnd = KalenderDateTimeRange(
        start: DateTime(2026, 9, 16),
        end: DateTime(2026, 9, 30),
      );

      expect(createEvents([buildBlock(recurrenceDaily)], {}, afterEnd), isEmpty);
    });
  });
}
