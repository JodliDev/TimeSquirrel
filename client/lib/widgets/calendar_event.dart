import 'dart:math';
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart';

import '../constants.dart';
import '../database/database.dart';
import '../database/timeblock/timeblock_dao.dart';
import '../methods.dart';

/// A [KalenderEvent] of an entry of [project], either a [TimeblockCalendarEvent] or a [RecordingCalendarEvent].
abstract class ProjectCalendarEvent extends KalenderEvent {
  final Project project;

  ProjectCalendarEvent({
    super.id,
    required super.start,
    required super.end,
    required this.project,
    super.interaction,
    super.multiDayRule,
    super.isAllDay,
  });

  /// The database entry represented by this event
  Object get entry;

  String? get description;

  @override
  bool layoutEquals(KalenderEvent other) {
    if (!super.layoutEquals(other)) return false;
    return other is ProjectCalendarEvent && other.runtimeType == runtimeType && other.entry == entry && other.start == start && other.end == end;
  }

  @override
  bool operator ==(Object other) {
    return super == other &&
        other is ProjectCalendarEvent &&
        other.runtimeType == runtimeType &&
        other.entry == entry &&
        other.start == start &&
        other.end == end;
  }

  @override
  int get hashCode => Object.hash(super.hashCode, entry, start, end);
}

/// A [ProjectCalendarEvent] representing an occurrence of a [Timeblock].
class TimeblockCalendarEvent extends ProjectCalendarEvent {
  final Timeblock timeblock;

  TimeblockCalendarEvent({
    super.id,
    required super.start,
    required super.end,
    required this.timeblock,
    required super.project,
    super.interaction,
    super.multiDayRule,
    super.isAllDay,
  });

  @override
  Timeblock get entry => timeblock;

  @override
  String? get description => timeblock.description;

  bool get isRecurring => timeblock.recurrence != recurrenceNone;

  @override
  TimeblockCalendarEvent copyWithData({required DateTime start, required DateTime end}) {
    return TimeblockCalendarEvent(
      id: id,
      start: start,
      end: end,
      timeblock: timeblock,
      project: project,
      interaction: interaction,
    );
  }
}

/// A [ProjectCalendarEvent] representing a [Recording].
/// Running recordings end at the time the event was created.
class RecordingCalendarEvent extends ProjectCalendarEvent {
  final Recording recording;

  RecordingCalendarEvent({
    super.id,
    required super.start,
    required super.end,
    required this.recording,
    required super.project,
    super.interaction,
  });

  @override
  Recording get entry => recording;

  @override
  String? get description => recording.description;

  bool get isRunning => recording.endTime == null;

  @override
  RecordingCalendarEvent copyWithData({required DateTime start, required DateTime end}) {
    return RecordingCalendarEvent(
      id: id,
      start: start,
      end: end,
      recording: recording,
      project: project,
      interaction: interaction,
    );
  }
}

/// An [EventsController] that lazily generates recurring occurrences for timeblocks
/// within the requested date range on demand.
/// If [showRecordings] is true, it also provides all recordings and only the recordings can be modified.
/// If [showTimeblocks] is false, no timeblocks are provided.
class CalendarEventsController extends EventsController {
  static const _recordingIdPrefix = 'recording_';

  Map<String, Project> _projects = {};
  List<Timeblock> _timeblocks = [];
  Map<String, List<Timeblock>> _overrides = {};
  List<Recording> _recordings = [];
  bool _showRecordings = false;
  bool _showTimeblocks = true;
  final Map<String, KalenderEvent> _eventsCache = {};

  void setTimeblocks(List<Timeblock> blocks, Map<String, Project> projects) {
    final split = splitOverrides(blocks);
    _timeblocks = split.timeblocks;
    _overrides = split.overrides;
    _projects = projects;
    _eventsCache.clear();
    notifyListeners();
  }

  void setRecordings(List<Recording> recordings, Map<String, Project> projects) {
    _recordings = recordings;
    _projects = projects;
    if (_showRecordings) {
      _eventsCache.removeWhere((key, _) => key.startsWith(_recordingIdPrefix));
      notifyListeners();
    }
  }

  bool get showRecordings => _showRecordings;
  set showRecordings(bool value) {
    if (value == _showRecordings) return;
    _showRecordings = value;
    // Timeblocks are read-only while recordings are shown
    _eventsCache.clear();
    notifyListeners();
  }

  bool get showTimeblocks => _showTimeblocks;
  set showTimeblocks(bool value) {
    if (value == _showTimeblocks) return;
    _showTimeblocks = value;
    _eventsCache.removeWhere((key, _) => !key.startsWith(_recordingIdPrefix));
    notifyListeners();
  }

  /// True if one of the recordings is still running
  bool get hasRunningRecording => _recordings.any((recording) => recording.endTime == null);

  /// Rebuilds the calendar, so running recordings grow to the current time
  void refresh() => notifyListeners();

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
  Iterable<KalenderEvent> eventsInRange(
    FloatingDateTimeRange dateTimeRange, {
    required MultiDayRule multiDayRule,
    bool includeMultiDayEvents = true,
    bool includeDayEvents = true,
    Location? location,
  }) {
    final wallClockRange = dateTimeRange.forLocation(location: location);
    final generatedEvents = <ProjectCalendarEvent>[];
    if (_showTimeblocks) {
      generateOccurrencesForRange(_timeblocks, _overrides, wallClockRange, (eventId, start, end, timeblock) {
        final project = _projects[timeblock.projectHashId];
        if(project != null) { //if a project was just created, projects is outdated
          generatedEvents.add(
            TimeblockCalendarEvent(
                id: eventId,
                start: start,
                end: end,
                timeblock: timeblock,
                project: project,
                interaction: EventInteraction.fromCanModify(!_showRecordings),
            ),
          );
        }
      });
    }
    if (_showRecordings) {
      _generateRecordings(generatedEvents);
    }

    for (final event in generatedEvents) {
      final cached = _eventsCache[event.id];
      // Recordings are always replaced, so running recordings grow to the current time
      if (cached is! ProjectCalendarEvent || cached.runtimeType != event.runtimeType
          || cached is RecordingCalendarEvent || cached.entry != event.entry) {
        _eventsCache[event.id] = event;
      }
    }

    final result = <KalenderEvent>[];
    for (final event in generatedEvents) {
      final cached = _eventsCache[event.id] ?? event;
      final floatingRange = cached.floatingRange(location: location);
      if (floatingRange.overlaps(dateTimeRange)) {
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

  void _generateRecordings(List<ProjectCalendarEvent> events) {
    final now = clock.now();
    for (final recording in _recordings) {
      final project = _projects[recording.projectHashId];
      if (project == null) continue; // if a project was just created, projects is outdated

      final start = recording.startDateTime;
      var end = recording.endDateTime ?? now;
      if (!end.isAfter(start)) {
        end = start.add(const Duration(minutes: 1));
      }
      final isRunning = recording.endTime == null;
      events.add(RecordingCalendarEvent(
        id: '$_recordingIdPrefix${recording.id}',
        start: start,
        end: end,
        recording: recording,
        project: project,
        // The end of a running recording is always now and it belongs to the current day
        interaction: EventInteraction(
          allowStartResize: true,
          allowEndResize: !isRunning,
          allowRescheduling: !isRunning,
        ),
      ));
    }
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
      // Recurring timeblocks are not generated past the last day of their recurrence
      final lastDay = block.endRecurrence != null && endOfDay(block.endRecurrence!).isBefore(range.end)
          ? endOfDay(block.endRecurrence!)
          : range.end;

      switch(block.recurrence) {
        case recurrenceDaily:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(lastDay)) {
            _addOccurrenceIfOverlaps(events, overrides, block, currentDay, range, callback);
            currentDay = addDays(currentDay, 1);
          }
          break;
        case recurrenceWeekly:
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(lastDay)) {
            if (currentDay.weekday == block.date.weekday) { // Make sure we are ignoring wrong weekdays. Not performant but failsafe
              _addOccurrenceIfOverlaps(events, overrides, block, currentDay, range, callback);
            }
            currentDay = addDays(currentDay, 1);
          }
          break;
        case recurrenceMonthly:
          // Like in iCalendar, months without the day of block.date (e.g. the 31st) are skipped
          var currentDay = block.date.isAfter(range.start) ? block.date : range.start;
          while (!currentDay.isAfter(lastDay)) {
            if (currentDay.day == block.date.day) {
              _addOccurrenceIfOverlaps(events, overrides, block, currentDay, range, callback);
            }
            currentDay = addDays(currentDay, 1);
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

/// Lays out timeblocks over the full width of a day in the background
/// and [RecordingCalendarEvent]s on top of them, indented by [recordingIndent] (relative to the width of the day).
/// With a [centerGap], timeblocks are placed in the left half and recordings in the right half instead, leaving
/// [centerGap] free on both sides of the center.
/// Overlapping events of the same kind are placed side by side.
class RecordingsLayoutStrategy extends EventLayoutStrategy {
  final double recordingIndent;
  final double? centerGap;

  const RecordingsLayoutStrategy({this.recordingIndent = 0.25, this.centerGap});

  @override
  EventLayoutDelegate createDelegate({
    required Iterable<KalenderEvent> events,
    required FloatingDateTime date,
    required KalenderTimeRange timeOfDayRange,
    required double heightPerMinute,
    required double? minimumTileHeight,
    required EventLayoutDelegateCache? cache,
    required Location? location,
  }) {
    return _RecordingsLayoutDelegate(
      recordingIndent: recordingIndent,
      centerGap: centerGap,
      events: events,
      date: date,
      heightPerMinute: heightPerMinute,
      timeOfDayRange: timeOfDayRange,
      minimumTileHeight: minimumTileHeight,
      layoutCache: cache ?? EventLayoutDelegateCache(),
      location: location,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RecordingsLayoutStrategy && other.recordingIndent == recordingIndent && other.centerGap == centerGap;

  @override
  int get hashCode => Object.hash(RecordingsLayoutStrategy, recordingIndent, centerGap);
}

class _RecordingsLayoutDelegate extends EventLayoutDelegate {
  final double recordingIndent;
  final double? centerGap;

  _RecordingsLayoutDelegate({
    required this.recordingIndent,
    required this.centerGap,
    required super.events,
    required super.heightPerMinute,
    required super.date,
    required super.location,
    required super.timeOfDayRange,
    required super.minimumTileHeight,
    required super.layoutCache,
  });

  /// Children are painted in this order, so recordings have to come last to be drawn on top
  @override
  List<KalenderEvent> sortEvents(Iterable<KalenderEvent> events) {
    int compare(KalenderEvent a, KalenderEvent b) {
      final aIsRecording = a is RecordingCalendarEvent;
      final bIsRecording = b is RecordingCalendarEvent;
      if (aIsRecording != bIsRecording) return aIsRecording ? 1 : -1;
      return a.start.compareTo(b.start);
    }
    return events.toList()..sort(compare);
  }

  /// Kalender builds (and paints) the tiles in this order rather than in the order of [sortEvents], so recordings have
  /// to come last here as well. Within each kind, entries are sorted by top (and longer ones first)
  @override
  List<VerticalLayoutData> sortVerticalLayoutData(List<VerticalLayoutData> layoutData) {
    final eventList = events.toList();
    bool isRecording(VerticalLayoutData data) => eventList[data.id] is RecordingCalendarEvent;
    int compare(VerticalLayoutData a, VerticalLayoutData b) {
      final aIsRecording = isRecording(a);
      if (aIsRecording != isRecording(b)) return aIsRecording ? 1 : -1;
      final byTop = a.top.compareTo(b.top);
      return byTop == 0 ? b.bottom.compareTo(a.bottom) : byTop;
    }
    return layoutData..sort(compare);
  }

  @override
  void performLayout(Size size) {
    final eventList = events.toList();
    final layoutData = calculateVerticalLayoutData(size);
    final timeblocks = <VerticalLayoutData>[];
    final recordings = <VerticalLayoutData>[];
    for (final data in layoutData) {
      (eventList[data.id] is RecordingCalendarEvent ? recordings : timeblocks).add(data);
    }

    final gap = centerGap;
    if (gap == null) {
      _layoutSideBySide(timeblocks, 0, size.width);
      _layoutSideBySide(recordings, size.width * recordingIndent, size.width);
    } else {
      final center = size.width / 2;
      _layoutSideBySide(timeblocks, 0, max(0, center - gap));
      _layoutSideBySide(recordings, min(size.width, center + gap), size.width);
    }
  }

  /// Places [layoutData] (sorted by top) between [left] and [right].
  /// Overlapping entries are distributed over lanes of equal width.
  void _layoutSideBySide(List<VerticalLayoutData> layoutData, double left, double right) {
    for (final group in groupVerticalLayoutData(layoutData)) {
      final laneBottoms = <double>[];
      final lanes = <int, int>{};
      for (final data in group.verticalLayoutData) {
        var lane = laneBottoms.indexWhere((bottom) => bottom <= data.top);
        if (lane == -1) {
          lane = laneBottoms.length;
          laneBottoms.add(data.bottom);
        } else {
          laneBottoms[lane] = data.bottom;
        }
        lanes[data.id] = lane;
      }

      final laneWidth = (right - left) / laneBottoms.length;
      for (final data in group.verticalLayoutData) {
        if (!hasChild(data.id)) continue;
        layoutChild(data.id, BoxConstraints.tightFor(width: laneWidth, height: data.height));
        positionChild(data.id, Offset(left + lanes[data.id]! * laneWidth, data.top));
      }
    }
  }
}
