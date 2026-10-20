import 'package:flutter_test/flutter_test.dart';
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
}
