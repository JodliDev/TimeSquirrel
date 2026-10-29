import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/methods.dart';

void main() {
  group('startOfWeek', () {
    tearDown(() => setFirstDayOfWeekIndex(DateTime.monday));

    test('returns the Monday of the week by default', () {
      expect(startOfWeek(DateTime(2026, 5, 13)), DateTime(2026, 5, 11)); // Wednesday
      expect(startOfWeek(DateTime(2026, 5, 17)), DateTime(2026, 5, 11)); // Sunday is the last day of the week
    });

    test('returns the same day when the date already is the first day of the week', () {
      expect(startOfWeek(DateTime(2026, 5, 11)), DateTime(2026, 5, 11));
    });

    test('strips the time of day', () {
      expect(startOfWeek(DateTime(2026, 5, 11, 23, 59, 59, 999)), DateTime(2026, 5, 11));
      expect(startOfWeek(DateTime(2026, 5, 13, 12, 30)), DateTime(2026, 5, 11));
    });

    test('treats Sunday as 0 and as 7 the same way', () {
      for (final sunday in [0, DateTime.sunday]) {
        setFirstDayOfWeekIndex(sunday);
        expect(startOfWeek(DateTime(2026, 5, 10)), DateTime(2026, 5, 10)); // Sunday
        expect(startOfWeek(DateTime(2026, 5, 13)), DateTime(2026, 5, 10)); // Wednesday
        expect(startOfWeek(DateTime(2026, 5, 16)), DateTime(2026, 5, 10)); // Saturday is the last day of the week
      }
    });

    test('supports a week starting on Saturday', () {
      setFirstDayOfWeekIndex(DateTime.saturday);
      expect(startOfWeek(DateTime(2026, 5, 16)), DateTime(2026, 5, 16)); // Saturday
      expect(startOfWeek(DateTime(2026, 5, 22)), DateTime(2026, 5, 16)); // Friday is the last day of the week
    });

    test('works for every combination of first day of the week and weekday', () {
      for (var firstDay = 0; firstDay <= DateTime.sunday; firstDay++) {
        setFirstDayOfWeekIndex(firstDay);
        final expectedWeekday = firstDay == 0 ? DateTime.sunday : firstDay;
        for (var offset = 0; offset < 14; offset++) {
          final date = DateTime(2026, 5, 4 + offset, 15, 45);
          final result = startOfWeek(date);
          final reason = 'firstDay: $firstDay, date: $date';
          expect(result.weekday, expectedWeekday, reason: reason);
          expect(result, normalizeDate(result), reason: reason);
          expect(result.isAfter(date), isFalse, reason: reason);
          expect(addDays(result, 7).isAfter(date), isTrue, reason: reason);
        }
      }
    });

    test('crosses month boundaries', () {
      expect(startOfWeek(DateTime(2026, 7, 2)), DateTime(2026, 6, 29));
    });

    test('crosses year boundaries', () {
      expect(startOfWeek(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
      setFirstDayOfWeekIndex(DateTime.sunday);
      expect(startOfWeek(DateTime(2027, 1, 2)), DateTime(2026, 12, 27));
    });

    test('handles leap years', () {
      expect(startOfWeek(DateTime(2028, 3, 2)), DateTime(2028, 2, 28));
      expect(startOfWeek(DateTime(2028, 3, 5)), DateTime(2028, 2, 28));
      setFirstDayOfWeekIndex(DateTime.tuesday);
      expect(startOfWeek(DateTime(2028, 3, 1)), DateTime(2028, 2, 29));
    });

    test('returns midnight across daylight saving changes', () {
      // Weeks containing the European and US daylight saving transitions of 2026
      for (final date in [
        DateTime(2026, 3, 29, 12), // EU: spring forward, Sunday
        DateTime(2026, 3, 30, 1), // EU: Monday after spring forward
        DateTime(2026, 10, 25, 23), // EU: fall back, Sunday
        DateTime(2026, 3, 8, 12), // US: spring forward, Sunday
        DateTime(2026, 11, 1, 23), // US: fall back, Sunday
      ]) {
        final result = startOfWeek(date);
        expect(result.weekday, DateTime.monday, reason: '$date');
        expect(result.hour, 0, reason: '$date');
        expect(result.minute, 0, reason: '$date');
      }
      expect(startOfWeek(DateTime(2026, 3, 29, 12)), DateTime(2026, 3, 23));
      expect(startOfWeek(DateTime(2026, 10, 25, 23)), DateTime(2026, 10, 19));
    });
  });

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
      expect(result.end, DateTime(2026, 5, 10, 23, 59, 59));
    });

    test('clamps start to the beginning of the end day when keepEndDay is set', () {
      final start = DateTime(2026, 5, 9, 22, 0);
      final end = DateTime(2026, 5, 10, 2, 0);
      final result = clampToSingleDay(start, end, keepEndDay: true);
      expect(result.start, DateTime(2026, 5, 10));
      expect(result.end, end);
    });
  });
}
