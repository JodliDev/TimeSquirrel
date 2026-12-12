import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart' show TimeOfDay, immutable;

/// A wall clock time of a day with second precision (unlike [TimeOfDay], which only has minutes).
@immutable
class WallTime implements Comparable<WallTime> {
  const WallTime({required this.hour, required this.minute, this.second = 0})
      : assert(hour >= 0 && hour < 24),
        assert(minute >= 0 && minute < 60),
        assert(second >= 0 && second < 60);

  WallTime.fromDateTime(DateTime time) : this(hour: time.hour, minute: time.minute, second: time.second);

  WallTime.fromTimeOfDay(TimeOfDay time) : this(hour: time.hour, minute: time.minute);

  WallTime.now() : this.fromDateTime(clock.now());

  final int hour;
  final int minute;
  final int second;

  /// Seconds since midnight
  int get inSeconds => hour * 3600 + minute * 60 + second;

  /// Hours since midnight, including fractions of an hour
  double get inFractionalHours => inSeconds / 3600.0;

  /// Drops the seconds, e.g. to use this time in a time picker.
  TimeOfDay toTimeOfDay() => TimeOfDay(hour: hour, minute: minute);

  /// Combines the day of [date] with this time.
  DateTime onDate(DateTime date) => DateTime(date.year, date.month, date.day, hour, minute, second);

  bool isBefore(WallTime other) => compareTo(other) < 0;
  bool isAfter(WallTime other) => compareTo(other) > 0;

  @override
  int compareTo(WallTime other) => inSeconds.compareTo(other.inSeconds);

  @override
  bool operator ==(Object other) =>
      other is WallTime && other.hour == hour && other.minute == minute && other.second == second;

  @override
  int get hashCode => Object.hash(hour, minute, second);

  @override
  String toString() => 'WallTime(${_twoDigits(hour)}:${_twoDigits(minute)}:${_twoDigits(second)})';

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
