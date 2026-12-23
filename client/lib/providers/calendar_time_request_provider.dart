import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A time that the calendar of the home screen should show in its day view (e.g. after a tap on a home screen widget).
/// Null once the home screen shows it.
final calendarTimeRequestProvider =
    NotifierProvider<CalendarTimeRequestNotifier, DateTime?>(CalendarTimeRequestNotifier.new);

class CalendarTimeRequestNotifier extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void show(DateTime time) => state = time;

  void clear() => state = null;
}
