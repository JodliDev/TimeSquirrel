import 'package:kalender/kalender.dart';

import '../../constants.dart';
import '../../database/database.dart';
import '../../methods.dart';

/// A [CalendarEvent] representing an occurrence of a [Timeblock].
class TimeblockCalendarEvent extends KalenderEvent {
  final Timeblock timeblock;

  TimeblockCalendarEvent({
    super.id,
    required super.start,
    required super.end,
    required this.timeblock,
    super.interaction,
    super.multiDayRule,
    super.isAllDay,
  });

  @override
  TimeblockCalendarEvent copyWithData({required DateTime start, required DateTime end}) {
    return TimeblockCalendarEvent(
      id: id,
      start: start,
      end: end,
      timeblock: timeblock
    );
  }

  @override
  bool layoutEquals(KalenderEvent other) {
    if (!super.layoutEquals(other)) return false;
    if (other is! TimeblockCalendarEvent) return false;
    return other.timeblock == timeblock && other.start == start;
  }

  @override
  bool operator ==(Object other) {
    return super == other &&
        other is TimeblockCalendarEvent &&
        other.timeblock == timeblock &&
        other.start == start;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, timeblock, start);
}

/// An [EventsController] that lazily generates recurring occurrences for timeblocks
/// within the requested date range on demand.
class LazyRecurrenceEventsController extends EventsController {
  List<Timeblock> _timeblocks = [];
  final Map<String, KalenderEvent> _eventsCache = {};

  List<Timeblock> get timeblocks => _timeblocks;

  void setTimeblocks(List<Timeblock> blocks) {
    _timeblocks = List.unmodifiable(blocks);
    _eventsCache.clear();
    notifyListeners();
  }

  @override
  Iterable<KalenderEvent> get events => _eventsCache.values;

  @override
  String addEvent(KalenderEvent event) {
    _eventsCache[event.id] = event;
    notifyListeners();
    return event.id;
  }

  @override
  List<String> addEvents(List<KalenderEvent> events) {
    final ids = <String>[];
    for (final event in events) {
      _eventsCache[event.id] = event;
      ids.add(event.id);
    }
    notifyListeners();
    return ids;
  }

  @override
  void removeEvent(KalenderEvent event) {
    _eventsCache.remove(event.id);
    notifyListeners();
  }

  @override
  void removeEvents(List<KalenderEvent> events) {
    for (final event in events) {
      _eventsCache.remove(event.id);
    }
    notifyListeners();
  }

  @override
  void removeById(String id) {
    _eventsCache.remove(id);
    notifyListeners();
  }

  @override
  void removeWhere(bool Function(String key, KalenderEvent element) test) {
    _eventsCache.removeWhere(test);
    notifyListeners();
  }

  @override
  void clearEvents() {
    _eventsCache.clear();
    notifyListeners();
  }

  @override
  List<String> replaceEvents(List<KalenderEvent> events) {
    _eventsCache.clear();
    return addEvents(events);
  }

  @override
  void updateEvent({
    required KalenderEvent event,
    required KalenderEvent updatedEvent,
  }) {
    updatedEvent.id = event.id;
    _eventsCache[event.id] = updatedEvent;
    notifyListeners();
  }

  @override
  KalenderEvent? byId(String id) => _eventsCache[id];

  @override
  Iterable<KalenderEvent> eventsFromDateTimeRange(
    InternalDateTimeRange dateTimeRange, {
    required MultiDayRule multiDayRule,
    bool includeMultiDayEvents = true,
    bool includeDayEvents = true,
    Location? location,
  }) {
    final wallClockRange = dateTimeRange.forLocation(location: location);
    final generatedEvents = generateOccurrencesForRange(_timeblocks, wallClockRange);

    for (final event in generatedEvents) {
      final cached = _eventsCache[event.id];
      if (cached == null || cached is! TimeblockCalendarEvent || cached.timeblock != event.timeblock) {
        _eventsCache[event.id] = event;
      }
    }

    final result = <KalenderEvent>[];
    for (final event in generatedEvents) {
      final cached = _eventsCache[event.id] ?? event;
      final internalRange = cached.internalRange(location: location);
      if (internalRange.overlaps(dateTimeRange)) {
        final isMultiDay = cached.spansMultipleDays(location: location, defaultRule: multiDayRule);
        if (isMultiDay && includeMultiDayEvents) {
          result.add(cached);
        } else if (!isMultiDay && includeDayEvents) {
          result.add(cached);
        }
      }
    }

    return result;
  }

  static List<TimeblockCalendarEvent> generateOccurrencesForRange(List<Timeblock> blocks, KalenderDateTimeRange range) {
    final events = <TimeblockCalendarEvent>[];

    final overrides = <String, Set<DateTime>>{};
    for (final block in blocks) {
      if (block.overrideFor != null && block.overrideFor!.isNotEmpty) {
        final normalized = normalizeDate(block.date);
        overrides.putIfAbsent(block.overrideFor!, () => <DateTime>{}).add(normalized);
      }
    }

    for (final block in blocks) {
      if (block.overrideDeletion == true) {
        continue;
      }

      final blockOverrides = overrides[block.syncIdHash];
      final recurrence = block.recurrence.toLowerCase();

      switch(recurrence) {
        case recurrenceDaily:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(range.end)) {
            final normalizedDay = normalizeDate(currentDay);
            if (blockOverrides == null || !blockOverrides.contains(normalizedDay)) {
              _addOccurrenceIfOverlaps(events, block, currentDay, range);
            }
            currentDay = DateTime(currentDay.year, currentDay.month, currentDay.day + 1);
          }
          break;
        case recurrenceWeekly:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(range.end)) {
            if (currentDay.weekday == block.date.weekday) { // Make sure we are ignoring wrong weekdays. Not performant but failsafe
              final normalizedDay = normalizeDate(currentDay);
              if (blockOverrides == null || !blockOverrides.contains(normalizedDay)) {
                _addOccurrenceIfOverlaps(events, block, currentDay, range);
              }
            }
            currentDay = currentDay.add(const Duration(days: 1));
          }
          break;
        default:
          if (!block.date.isBefore(range.start) && !block.date.isAfter(range.end)) {
            final normalizedDay = normalizeDate(block.date);
            if (blockOverrides == null || !blockOverrides.contains(normalizedDay)) {
              _addOccurrenceIfOverlaps(events, block, block.date, range);
            }
          }
          break;
      }
    }

    return events;
  }

  static void _addOccurrenceIfOverlaps(
    List<TimeblockCalendarEvent> events,
    Timeblock block,
    DateTime day,
    KalenderDateTimeRange range,
  ) {
    final start = DateTime(
      day.year,
      day.month,
      day.day,
      block.startTime.hour,
      block.startTime.minute,
    );
    var duration = block.endTime.difference(block.startTime);
    final end = start.add(duration);

    if (start.isBefore(range.end) && end.isAfter(range.start)) {
      final eventId = '${block.id}_${day.year}_${day.month}_${day.day}';
      events.add(
        TimeblockCalendarEvent(
          id: eventId,
          start: start,
          end: end,
          timeblock: block
        ),
      );
    }
  }
}
