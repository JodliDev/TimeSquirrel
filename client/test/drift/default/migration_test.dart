// dart format width=80
// ignore_for_file: unused_local_variable, unused_import
import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:client/database/database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'generated/schema.dart';

import 'generated/schema_v4.dart' as v4;
import 'generated/schema_v5.dart' as v5;
import 'generated/schema_v6.dart' as v6;
import 'generated/schema_v7.dart' as v7;

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('simple database migrations', () {
    // These simple tests verify all possible schema updates with a simple (no
    // data) migration. This is a quick way to ensure that written database
    // migrations properly alter the schema.
    const versions = GeneratedHelper.versions;
    for (final fromVersion in versions.take(versions.length - 1)) {
      test('from $fromVersion to 7', () async {
        final schema = await verifier.schemaAt(fromVersion);
        final db = AppDatabase(schema.newConnection());
        await verifier.migrateAndValidate(db, 7);
        await db.close();
      });
    }
  });

  test("migration from v4 to v5 preserves timeblocks data", () async {
    final oldTimeblocksData = <v4.TimeblocksData>[
      const v4.TimeblocksData(
        id: 1,
        title: 'Meeting',
        date: 1700000000,
        startTime: 1700000000,
        endTime: 1700003600,
      ),
    ];
    final expectedNewTimeblocksData = <v5.TimeblocksData>[
      const v5.TimeblocksData(
        id: 1,
        title: 'Meeting',
        date: 1700000000,
        startTime: 1700000000,
        endTime: 1700003600,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 4,
      newVersion: 5,
      createOld: v4.DatabaseAtV4.new,
      createNew: v5.DatabaseAtV5.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.timeblocks, oldTimeblocksData);
      },
      validateItems: (newDb) async {
        expect(expectedNewTimeblocksData,
            await newDb.select(newDb.timeblocks).get());
      },
    );
  });

  test("migration from v5 to v6 preserves timeblocks data", () async {
    final oldTimeblocksData = <v5.TimeblocksData>[
      const v5.TimeblocksData(
        id: 1,
        title: 'Meeting',
        date: 1700000000,
        startTime: 1700000000,
        endTime: 1700003600,
      ),
    ];
    final expectedNewTimeblocksData = <v6.TimeblocksData>[
      const v6.TimeblocksData(
        id: 1,
        title: 'Meeting',
        date: 1700000000,
        startTime: 1700000000,
        endTime: 1700003600,
      ),
    ];

    await verifier.testWithDataIntegrity(
      oldVersion: 5,
      newVersion: 6,
      createOld: v5.DatabaseAtV5.new,
      createNew: v6.DatabaseAtV6.new,
      openTestedDatabase: AppDatabase.new,
      createItems: (batch, oldDb) {
        batch.insertAll(oldDb.timeblocks, oldTimeblocksData);
      },
      validateItems: (newDb) async {
        expect(expectedNewTimeblocksData,
            await newDb.select(newDb.timeblocks).get());
      },
    );
  });
}
