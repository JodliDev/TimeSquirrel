import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show BuildContext, Builder, DefaultWidgetsLocalizations, Localizations, Locale, MaterialLocalizations, SizedBox;
import 'package:time_squirrel_client/l10n/first_day_of_week_localizations.dart';
import 'package:time_squirrel_client/methods.dart';

void main() {
  group('firstDayOfWeekOf', () {
    // The first day of the week is changed in the date symbols of intl, which are shared by all tests
    tearDown(() async {
      for (final locale in const [Locale('en', 'US'), Locale('de')]) {
        await const FirstDayOfWeekMaterialLocalizationsDelegate(null).load(locale);
      }
    });

    /// Pumps the localizations of the app for [locale] and the chosen first day of the week [override]
    Future<BuildContext> pumpLocalizations(WidgetTester tester, Locale locale, [int? override]) async {
      late BuildContext result;
      await tester.pumpWidget(Localizations(
        locale: locale,
        delegates: [FirstDayOfWeekMaterialLocalizationsDelegate(override), DefaultWidgetsLocalizations.delegate],
        child: Builder(builder: (context) {
          result = context;
          return const SizedBox();
        }),
      ));
      return result;
    }

    testWidgets('uses the region of the locale', (tester) async {
      expect(firstDayOfWeekOf(await pumpLocalizations(tester, const Locale('en', 'US'))), DateTime.sunday);
      expect(firstDayOfWeekOf(await pumpLocalizations(tester, const Locale('en', 'GB'))), DateTime.monday);
      expect(firstDayOfWeekOf(await pumpLocalizations(tester, const Locale('de'))), DateTime.monday);
    });

    testWidgets('uses the chosen first day of the week instead of the one of the locale', (tester) async {
      final context = await pumpLocalizations(tester, const Locale('de'), DateTime.sunday);
      expect(firstDayOfWeekOf(context), DateTime.sunday);
      expect(MaterialLocalizations.of(context).firstDayOfWeekIndex, 0);
      expect(localeFirstDayOfWeekOf(context), DateTime.monday);
      // Everything else stays translated
      expect(MaterialLocalizations.of(context).cancelButtonLabel, 'Abbrechen');
      // Without a chosen first day of the week, the one of the region is restored
      expect(firstDayOfWeekOf(await pumpLocalizations(tester, const Locale('de'))), DateTime.monday);

      final saturday = await pumpLocalizations(tester, const Locale('en', 'US'), DateTime.saturday);
      expect(firstDayOfWeekOf(saturday), DateTime.saturday);
      expect(localeFirstDayOfWeekOf(saturday), DateTime.sunday);
    });
  });

  group('startOfWeek', () {
    test('returns the Monday of weeks starting on Monday', () {
      expect(startOfWeek(DateTime(2026, 5, 13), DateTime.monday), DateTime(2026, 5, 11)); // Wednesday
      expect(startOfWeek(DateTime(2026, 5, 17), DateTime.monday), DateTime(2026, 5, 11)); // Sunday is the last day of the week
    });

    test('returns the same day when the date already is the first day of the week', () {
      expect(startOfWeek(DateTime(2026, 5, 11), DateTime.monday), DateTime(2026, 5, 11));
    });

    test('strips the time of day', () {
      expect(startOfWeek(DateTime(2026, 5, 11, 23, 59, 59, 999), DateTime.monday), DateTime(2026, 5, 11));
      expect(startOfWeek(DateTime(2026, 5, 13, 12, 30), DateTime.monday), DateTime(2026, 5, 11));
    });

    test('treats Sunday as 0 and as 7 the same way', () {
      for (final sunday in [0, DateTime.sunday]) {
        expect(startOfWeek(DateTime(2026, 5, 10), sunday), DateTime(2026, 5, 10)); // Sunday
        expect(startOfWeek(DateTime(2026, 5, 13), sunday), DateTime(2026, 5, 10)); // Wednesday
        expect(startOfWeek(DateTime(2026, 5, 16), sunday), DateTime(2026, 5, 10)); // Saturday is the last day of the week
      }
    });

    test('supports a week starting on Saturday', () {
      expect(startOfWeek(DateTime(2026, 5, 16), DateTime.saturday), DateTime(2026, 5, 16)); // Saturday
      expect(startOfWeek(DateTime(2026, 5, 22), DateTime.saturday), DateTime(2026, 5, 16)); // Friday is the last day of the week
    });

    test('works for every combination of first day of the week and weekday', () {
      for (var firstDay = 0; firstDay <= DateTime.sunday; firstDay++) {
        final expectedWeekday = firstDay == 0 ? DateTime.sunday : firstDay;
        for (var offset = 0; offset < 14; offset++) {
          final date = DateTime(2026, 5, 4 + offset, 15, 45);
          final result = startOfWeek(date, firstDay);
          final reason = 'firstDay: $firstDay, date: $date';
          expect(result.weekday, expectedWeekday, reason: reason);
          expect(result, normalizeDate(result), reason: reason);
          expect(result.isAfter(date), isFalse, reason: reason);
          expect(addDays(result, 7).isAfter(date), isTrue, reason: reason);
        }
      }
    });

    test('crosses month boundaries', () {
      expect(startOfWeek(DateTime(2026, 7, 2), DateTime.monday), DateTime(2026, 6, 29));
    });

    test('crosses year boundaries', () {
      expect(startOfWeek(DateTime(2027, 1, 1), DateTime.monday), DateTime(2026, 12, 28));
      expect(startOfWeek(DateTime(2027, 1, 2), DateTime.sunday), DateTime(2026, 12, 27));
    });

    test('handles leap years', () {
      expect(startOfWeek(DateTime(2028, 3, 2), DateTime.monday), DateTime(2028, 2, 28));
      expect(startOfWeek(DateTime(2028, 3, 5), DateTime.monday), DateTime(2028, 2, 28));
      expect(startOfWeek(DateTime(2028, 3, 1), DateTime.tuesday), DateTime(2028, 2, 29));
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
        final result = startOfWeek(date, DateTime.monday);
        expect(result.weekday, DateTime.monday, reason: '$date');
        expect(result.hour, 0, reason: '$date');
        expect(result.minute, 0, reason: '$date');
      }
      expect(startOfWeek(DateTime(2026, 3, 29, 12), DateTime.monday), DateTime(2026, 3, 23));
      expect(startOfWeek(DateTime(2026, 10, 25, 23), DateTime.monday), DateTime(2026, 10, 19));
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
