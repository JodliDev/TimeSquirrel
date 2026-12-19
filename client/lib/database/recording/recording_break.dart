import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:material_ui/material_ui.dart' show immutable;

import '../../methods.dart';
import '../../wall_time.dart';

/// A break within a recording, on the day of the recording. Breaks are not counted as recorded time.
@immutable
class RecordingBreak {
  final WallTime start;
  final WallTime end;

  const RecordingBreak({required this.start, required this.end});

  Duration get duration => Duration(seconds: max(0, end.inSeconds - start.inSeconds));

  factory RecordingBreak.fromJson(Map<String, dynamic> json) => RecordingBreak(
        start: _parseTime(json['start'] as String),
        end: _parseTime(json['end'] as String),
      );

  Map<String, dynamic> toJson() => {
        'start': format24hTimeWithSeconds(start),
        'end': format24hTimeWithSeconds(end),
      };

  static WallTime _parseTime(String value) {
    final parts = value.split(':');
    return WallTime(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
      second: parts.length > 2 ? int.parse(parts[2]) : 0,
    );
  }

  /// [breaks] clamped to the time from [start] to [end], sorted, with overlapping breaks merged and empty ones removed.
  static List<RecordingBreak> normalize(Iterable<RecordingBreak> breaks, WallTime start, WallTime end) {
    final sorted = [
      for (final entry in breaks)
        RecordingBreak(
          start: entry.start.isBefore(start) ? start : entry.start,
          end: entry.end.isAfter(end) ? end : entry.end,
        ),
    ].where((entry) => entry.end.isAfter(entry.start)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final merged = <RecordingBreak>[];
    for (final entry in sorted) {
      if (merged.isNotEmpty && !entry.start.isAfter(merged.last.end)) {
        if (entry.end.isAfter(merged.last.end)) {
          merged.last = RecordingBreak(start: merged.last.start, end: entry.end);
        }
      } else {
        merged.add(entry);
      }
    }
    return merged;
  }

  @override
  bool operator ==(Object other) => other is RecordingBreak && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'RecordingBreak($start - $end)';
}

/// Stores the breaks of a recording as a JSON array of `{"start": "HH:mm:ss", "end": "HH:mm:ss"}` objects (in the
/// database) and as a list of these objects in JSON.
class BreakListConverter extends TypeConverter<List<RecordingBreak>, String>
    with JsonTypeConverter2<List<RecordingBreak>, String, List<dynamic>> {
  const BreakListConverter();

  @override
  List<RecordingBreak> fromSql(String fromDb) {
    // Most recordings have no breaks, so they skip decoding
    if (fromDb == '[]') return const [];
    return fromJson(jsonDecode(fromDb) as List<dynamic>);
  }

  @override
  String toSql(List<RecordingBreak> value) => value.isEmpty ? '[]' : jsonEncode(toJson(value));

  @override
  List<RecordingBreak> fromJson(List<dynamic> json) =>
      json.map((entry) => RecordingBreak.fromJson(entry as Map<String, dynamic>)).toList();

  @override
  List<dynamic> toJson(List<RecordingBreak> value) => value.map((entry) => entry.toJson()).toList();
}
