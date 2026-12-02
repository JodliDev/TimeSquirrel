import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/database/tables.dart';

void main() {
  group('WallTime', () {
    test('keeps seconds from a DateTime and drops them for a TimeOfDay', () {
      final time = WallTime.fromDateTime(DateTime(2026, 12, 2, 9, 5, 42));
      expect(time, const WallTime(hour: 9, minute: 5, second: 42));
      expect(time.inSeconds, 9 * 3600 + 5 * 60 + 42);
      expect(time.toTimeOfDay(), const TimeOfDay(hour: 9, minute: 5));
      expect(time.onDate(DateTime(2026, 1, 3, 17)), DateTime(2026, 1, 3, 9, 5, 42));
    });

    test('compares by seconds', () {
      const a = WallTime(hour: 10, minute: 0, second: 1);
      const b = WallTime(hour: 10, minute: 0, second: 2);
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a == const WallTime(hour: 10, minute: 0, second: 1), isTrue);
      expect(a == const WallTime(hour: 10, minute: 0), isFalse);
    });
  });

  group('WallTimeConverter', () {
    const converter = WallTimeConverter();

    test('stores HH:mm:ss', () {
      expect(converter.toSql(const WallTime(hour: 7, minute: 3, second: 9)), '07:03:09');
      expect(converter.fromSql('07:03:09'), const WallTime(hour: 7, minute: 3, second: 9));
    });

    test('reads entries stored as HH:mm without seconds', () {
      expect(converter.fromSql('23:59'), const WallTime(hour: 23, minute: 59));
    });
  });
}
