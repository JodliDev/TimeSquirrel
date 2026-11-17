import 'package:kalender/kalender.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../methods.dart';

/// A [CalendarEvent] representing an occurrence of a [Timeblock].
class TimeblockCalendarEvent extends KalenderEvent {
  final Timeblock timeblock;
  final Project project;

  TimeblockCalendarEvent({
    super.id,
    required super.start,
    required super.end,
    required this.timeblock,
    required this.project,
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
      timeblock: timeblock,
      project: project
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
  Map<int, Project> _projects = {};
  List<Timeblock> _timeblocks = [];
  Map<String, List<Timeblock>> _overrides = {};
  final Map<String, KalenderEvent> _eventsCache = {};

  void setTimeblocks(List<Timeblock> blocks, Map<int, Project> projects) {
    final split = splitOverrides(blocks);
    _timeblocks = split.timeblocks;
    _overrides = split.overrides;
    _projects = projects;
    _eventsCache.clear();
    notifyListeners();
  }

  /// Splits [blocks] into all timeblocks that should be displayed
  /// and a map of all overrides, keyed by the syncIdHash of the timeblock they override.
  /// The result can be passed to [generateOccurrencesForRange].
  static ({List<Timeblock> timeblocks, Map<String, List<Timeblock>> overrides}) splitOverrides(List<Timeblock> blocks) {
    final timeblocks = <Timeblock>[];
    final overrides = <String, List<Timeblock>>{};
    for (final entry in blocks) {
      if (entry.overrideFor != null) {
        overrides.putIfAbsent(entry.overrideFor!, () => []).add(entry);
      }
      timeblocks.add(entry);
    }
    return (timeblocks: timeblocks, overrides: overrides);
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
    final generatedEvents = <TimeblockCalendarEvent>[];
    generateOccurrencesForRange(_timeblocks, _overrides, wallClockRange, (eventId, start, end, timeblock) {
      final project = _projects[timeblock.projectId];
      if(project != null) { //if a project was just created, projects is outdated
        generatedEvents.add(
          TimeblockCalendarEvent(
              id: eventId,
              start: start,
              end: end,
              timeblock: timeblock,
              project: project
          ),
        );
      }
    });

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

  static void generateOccurrencesForRange(
    List<Timeblock> blocks,
    Map<String,
    List<Timeblock>> overrides,
    KalenderDateTimeRange range,
      Function(String, DateTime, DateTime, Timeblock,) callback,
  ) {
    final events = <TimeblockCalendarEvent>[];

    for (final block in blocks) {
      final recurrence = block.recurrence.toLowerCase();
      // Recurring timeblocks are not generated past the last day of their recurrence
      final lastDay = block.endRecurrence != null && endOfDay(block.endRecurrence!).isBefore(range.end)
          ? endOfDay(block.endRecurrence!)
          : range.end;

      switch(recurrence) {
        case recurrenceDaily:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(lastDay)) {
            _addOccurrenceIfOverlaps(events, overrides, block, currentDay, range, callback);
            currentDay = DateTime(currentDay.year, currentDay.month, currentDay.day + 1);
          }
          break;
        case recurrenceWeekly:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(lastDay)) {
            if (currentDay.weekday == block.date.weekday) { // Make sure we are ignoring wrong weekdays. Not performant but failsafe
              _addOccurrenceIfOverlaps(events, overrides, block, currentDay, range, callback);
            }
            currentDay = currentDay.add(const Duration(days: 1));
          }
          break;
        default:
          if (!block.date.isBefore(range.start) && !block.date.isAfter(range.end)) {
            _addOccurrenceIfOverlaps(events, overrides, block, block.date, range, callback);
          }
          break;
      }
    }
  }

  static void _addOccurrenceIfOverlaps(
    List<TimeblockCalendarEvent> events,
    Map<String, List<Timeblock>> overrides,
    Timeblock block,
    DateTime day,
    KalenderDateTimeRange range,
    Function(String, DateTime, DateTime, Timeblock,) callback,
  ) {
    if (block.isExceptionOn(day)) {
      return;
    }
    final overrideEntries = overrides[block.syncIdHash];
    for(final entry in overrideEntries ?? []) {
      if (entry?.date == normalizeDate(day)) {
        return;
      }
    }

    final start = combineDateAndTime(day, block.startTime);
    final end = combineDateAndTime(day, block.endTime);

    if (start.isBefore(range.end) && end.isAfter(range.start)) {
      final eventId = '${block.id}_${day.year}_${day.month}_${day.day}';
      callback(eventId, start, end, block);
    }
  }
}
