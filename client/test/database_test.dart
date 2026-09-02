// Example on how to test your application's database code.
import 'package:client/database/database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase database;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() => database.close());

  test('can insert and get timeblocks', () async {
    final now = DateTime.now();
    await database.insertTimeblock(TimeblocksCompanion.insert(
      title: const Value('Meeting'),
      date: now,
      startTime: now,
      endTime: now.add(const Duration(hours: 1)),
    ));

    final result = await database.getAllTimeblocks();
    expect(result.length, 1);
    expect(result.first.title, 'Meeting');
  });
}
