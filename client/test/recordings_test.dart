import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:time_squirrel_client/widgets/payment_form_field.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DatabaseConnection inMemory;
  late AppDatabase database;

  setUp(() {
    inMemory = DatabaseConnection(NativeDatabase.memory());
    database = AppDatabase.forTesting(inMemory);
  });

  tearDown(() async {
    await database.close();
  });

  test('Database CRUD for Recordings table', () async {
    final now = DateTime(2026, 10, 3, 16, 30, 0);
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Work Project', color: Colors.blue),
    );

    // Insert recording
    final recId = await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectId: projId,
        date: normalizeDate(now),
        startTime: WallTime.fromDateTime(now),
        endTime: const Value(null),
      ),
    );

    var all = await database.recordingDao.getAllRecordings();
    expect(all.length, 1);
    expect(all.first.id, recId);
    expect(all.first.projectId, projId);
    expect(all.first.endTime, isNull);

    // Update recording (stop recording)
    final stopTime = now.add(const Duration(minutes: 30));
    await database.recordingDao.updateRecording(
      all.first.copyWith(endTime: Value(WallTime.fromDateTime(stopTime))),
    );

    all = await database.recordingDao.getAllRecordings();
    expect(all.first.endTime, WallTime.fromDateTime(stopTime));

    // Delete recording
    await database.recordingDao.deleteEntry(recId);
    all = await database.recordingDao.getAllRecordings();
    expect(all, isEmpty);
    final deletions = await database.select(database.deletions).get();
    expect(deletions.length, 1);
    expect(deletions.first.table, 'recordings');
  });

  group('Recordings spanning midnight', () {
    late int projId;

    setUp(() async {
      projId = await database.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Work Project', color: Colors.blue),
      );
    });

    Future<Recording> insertOpenRecording(DateTime start) async {
      final id = await database.recordingDao.insertRecording(
        RecordingsCompanion.insert(
          projectId: projId,
          date: normalizeDate(start),
          startTime: WallTime.fromDateTime(start),
          endTime: const Value(null),
        ),
      );
      return (await database.recordingDao.getAllRecordings()).firstWhere((r) => r.id == id);
    }

    Future<List<Recording>> sortedRecordings() async {
      return (await database.recordingDao.getAllRecordings())..sort((a, b) => a.startDateTime.compareTo(b.startDateTime));
    }

    test('splitOpenRecordingsSpanningMidnight splits open recordings from previous days', () async {
      await insertOpenRecording(DateTime(2026, 10, 1, 22, 0));

      await database.recordingDao.splitOpenRecordingsSpanningMidnight(DateTime(2026, 10, 3, 9, 0));

      final all = await sortedRecordings();
      expect(all.length, 3);
      expect(all[0].startTime, const WallTime(hour: 22, minute: 0));
      expect(all[0].endTime, lastWallTime);
      expect(all[1].date, DateTime(2026, 10, 2));
      expect(all[1].startTime, const WallTime(hour: 0, minute: 0));
      expect(all[1].endTime, lastWallTime);
      expect(all[2].date, DateTime(2026, 10, 3));
      expect(all[2].startTime, const WallTime(hour: 0, minute: 0));
      expect(all[2].endTime, isNull);
      expect(all.every((r) => r.projectId == projId), isTrue);
      expect(all.map((r) => r.syncIdHash).toSet().length, 3);
    });

    test('splitOpenRecordingsSpanningMidnight leaves recordings of the current day untouched', () async {
      await insertOpenRecording(DateTime(2026, 10, 3, 8, 0));

      await database.recordingDao.splitOpenRecordingsSpanningMidnight(DateTime(2026, 10, 3, 9, 0));

      final all = await sortedRecordings();
      expect(all.length, 1);
      expect(all.first.endTime, isNull);
    });

    test('split pieces get deterministic syncIdHashes and are not inserted twice', () async {
      final original = await insertOpenRecording(DateTime(2026, 10, 2, 22, 0));
      final now = DateTime(2026, 10, 3, 9, 0);

      await database.recordingDao.splitOpenRecordingsSpanningMidnight(now);
      var all = await sortedRecordings();
      expect(all.length, 2);
      expect(all[1].syncIdHash, deriveSyncIdHash(original.syncIdHash, '2026-10-03'));

      // Simulates another device that still has the original recording open
      await database.recordingDao.updateRecording(all[0].copyWith(endTime: const Value(null)));
      await database.recordingDao.splitOpenRecordingsSpanningMidnight(now);
      all = await sortedRecordings();
      expect(all.length, 2);
    });

    test('stopRecording splits a recording started on a previous day', () async {
      final recording = await insertOpenRecording(DateTime(2026, 10, 1, 22, 0));

      await database.recordingDao.stopRecording(recording, DateTime(2026, 10, 3, 9, 30));

      final all = await sortedRecordings();
      expect(all.length, 3);
      expect(all[0].endTime, lastWallTime);
      expect(all[1].startTime, const WallTime(hour: 0, minute: 0));
      expect(all[1].endTime, lastWallTime);
      expect(all[2].startTime, const WallTime(hour: 0, minute: 0));
      expect(all[2].endTime, const WallTime(hour: 9, minute: 30));
    });

    test('split pieces keep the payment of the original recording', () async {
      final recording = await insertOpenRecording(DateTime(2026, 10, 2, 22, 0));
      await database.recordingDao.updateRecording(recording.copyWith(paymentType: paymentTypeHourly, payment: const Value(80)));

      await database.recordingDao.splitOpenRecordingsSpanningMidnight(DateTime(2026, 10, 3, 9, 0));

      final all = await sortedRecordings();
      expect(all.length, 2);
      expect(all.every((r) => r.paymentType == paymentTypeHourly && r.payment == 80), isTrue);
    });

    test('stopRecording exactly at midnight does not create an empty recording', () async {
      final recording = await insertOpenRecording(DateTime(2026, 10, 1, 22, 0));

      await database.recordingDao.stopRecording(recording, DateTime(2026, 10, 2));

      final all = await sortedRecordings();
      expect(all.length, 1);
      expect(all.first.endTime, lastWallTime);
    });
  });

  testWidgets('ProjectAutocompleteFormField renders projects and supports selection', (tester) async {
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Client Work', color: Colors.green),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ProjectAutocompleteFormField(
              value: projId,
              onChanged: (val) {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(find.text('Client Work'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  group('ProjectAutocompleteFormField', () {
    Future<List<int>> pumpField(WidgetTester tester, List<Project> selected) async {
      final ids = [
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Alpha', color: Colors.red)),
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Beta', color: Colors.blue)),
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Better', color: Colors.green)),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            AppDatabase.provider.overrideWith((ref) => database),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: ProjectAutocompleteFormField(onChanged: selected.add),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return ids;
    }

    Future<void> cleanUp(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('suggests matching projects with "Add new project" last', (tester) async {
      await pumpField(tester, []);

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.pumpAndSettle();
      expect(find.byType(ListTile), findsNWidgets(4));

      await tester.enterText(find.byType(ProjectAutocompleteFormField), 'bet');
      await tester.pumpAndSettle();
      final tiles = tester.widgetList<ListTile>(find.byType(ListTile)).toList();
      expect(tiles.length, 3);
      expect(find.descendant(of: find.byWidget(tiles[0]), matching: find.text('Beta')), findsOneWidget);
      expect(find.descendant(of: find.byWidget(tiles[1]), matching: find.text('Better')), findsOneWidget);
      expect(find.descendant(of: find.byWidget(tiles[2]), matching: find.text('Add new project...')), findsOneWidget);

      await cleanUp(tester);
    });

    testWidgets('pressing Enter selects the first suggestion', (tester) async {
      final selected = <Project>[];
      final ids = await pumpField(tester, selected);

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.enterText(find.byType(ProjectAutocompleteFormField), 'bet');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(selected.map((project) => project.id), [ids[1]]);
      expect(find.byType(ListTile), findsNothing);

      await cleanUp(tester);
    });

    testWidgets('"Add new project" opens dialog prefilled with the typed text', (tester) async {
      final selected = <Project>[];
      await pumpField(tester, selected);

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.enterText(find.byType(ProjectAutocompleteFormField), 'Gamma');
      await tester.pumpAndSettle();
      // Only "Add new project" is left, so Enter selects it
      expect(find.byType(ListTile), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(TextFormField, 'Gamma'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      final created = (await database.projectDao.getAllProjects()).singleWhere((p) => p.name == 'Gamma');
      expect(selected, [created]);

      await cleanUp(tester);
    });
  });

  testWidgets('Play button starts recording and switches to stop button; Stop button stops recording',
      (tester) async {
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Active Project', color: Colors.orange),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Play button is present
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsNothing);

    // Press Play without selecting project - should not insert
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();
    expect(await database.recordingDao.getAllRecordings(), isEmpty);

    // Select project in autocomplete field
    await tester.tap(find.byType(ProjectAutocompleteFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Active Project').last);
    await tester.pumpAndSettle();

    // Press Play button with selected project
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();

    // Verify Recording entry created in DB
    final recordings = await database.recordingDao.getAllRecordings();
    expect(recordings.length, 1);
    expect(recordings.first.projectId, projId);
    expect(recordings.first.endTime, isNull);

    // Verify Stop button is now displayed
    expect(find.byIcon(Icons.stop), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsNothing);

    // Press Stop button
    await tester.tap(find.byIcon(Icons.stop));
    await tester.pumpAndSettle();

    // Verify Recording updated with endTime not null
    final updatedRecordings = await database.recordingDao.getAllRecordings();
    expect(updatedRecordings.first.endTime, isNotNull);

    // Play button should be shown again
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Payment of the recording controls starts with the project defaults and cycles per tap',
      (tester) async {
    await database.projectDao.addProject(
      name: 'Paid Project',
      color: Colors.orange,
      defaultPaymentType: paymentTypeHourly,
      defaultPayment: 50,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();

    bool paymentEnabled() => tester.widget<TextField>(
        find.descendant(of: find.byType(PaymentFormField), matching: find.byType(TextField))
    ).enabled ?? true;

    // Without project: no payment
    expect(find.byIcon(paymentTypeIcon(paymentTypeNone)), findsOneWidget);
    expect(paymentEnabled(), isFalse);

    await tester.tap(find.byType(ProjectAutocompleteFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paid Project').last);
    await tester.pumpAndSettle();

    // Project defaults are taken over
    expect(find.byIcon(paymentTypeIcon(paymentTypeHourly)), findsOneWidget);
    expect(find.widgetWithText(PaymentFormField, 'Hourly rate'), findsOneWidget);
    expect(find.widgetWithText(PaymentFormField, '50'), findsOneWidget);

    // Cycles HOURLY -> PER_TASK -> none -> HOURLY
    await tester.tap(find.byIcon(paymentTypeIcon(paymentTypeHourly)));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(PaymentFormField, 'Payment per task'), findsOneWidget);
    await tester.tap(find.byIcon(paymentTypeIcon(paymentTypePerTask)));
    await tester.pumpAndSettle();
    expect(paymentEnabled(), isFalse);
    await tester.tap(find.byIcon(paymentTypeIcon(paymentTypeNone)));
    await tester.pumpAndSettle();
    expect(find.byIcon(paymentTypeIcon(paymentTypeHourly)), findsOneWidget);
    expect(paymentEnabled(), isTrue);

    // The payment is saved with the recording
    await tester.enterText(find.byType(PaymentFormField), '65');
    // Values are taken over when the field loses focus
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();
    var recording = (await database.recordingDao.getAllRecordings()).single;
    expect(recording.paymentType, paymentTypeHourly);
    expect(recording.payment, 65);

    // Changes while recording are saved to the active recording
    await tester.tap(find.byIcon(paymentTypeIcon(paymentTypeHourly)));
    await tester.pumpAndSettle();
    recording = (await database.recordingDao.getAllRecordings()).single;
    expect(recording.paymentType, paymentTypePerTask);
    expect(recording.payment, 65);

    await tester.tap(find.byIcon(Icons.stop));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Active timeblock pre-selects project in recording dropdown',
      (tester) async {
    final now = DateTime.now();
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Scheduled Sprint', color: Colors.purple),
    );

    // Insert timeblock active at current time
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Current Meeting'),
        date: normalizeDate(now),
        startTime: TimeOfDay.fromDateTime(DateTime(now.year, now.month, now.day, now.hour, 0)),
        endTime: TimeOfDay.fromDateTime(DateTime(now.year, now.month, now.day, (now.hour + 1) % 24, 0)),
        recurrence: recurrenceNone,
        projectId: projId,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Dropdown should pre-select 'Scheduled Sprint'
    expect(find.text('Scheduled Sprint'), findsWidgets);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });

  testWidgets('Recordings are rendered on the right side and active recording displays duration',
      (tester) async {
    final now = DateTime.now();
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Past Work', color: Colors.teal),
    );

    // Insert a completed recording earlier today
    final startPast = DateTime(now.year, now.month, now.day, (now.hour - 2 + 24) % 24, 0);
    final endPast = DateTime(now.year, now.month, now.day, (now.hour - 1 + 24) % 24, 0);
    await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectId: projId,
        date: normalizeDate(now),
        startTime: WallTime.fromDateTime(startPast),
        endTime: Value(WallTime.fromDateTime(endPast)),
      ),
    );

    // Insert an active recording
    final startActive = now.subtract(const Duration(minutes: 5, seconds: 12));
    await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectId: projId,
        date: normalizeDate(now),
        startTime: WallTime.fromDateTime(startActive),
        endTime: const Value(null),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify past and active recording are displayed
    expect(find.byType(EventCardTile), findsNWidgets(2));

    // Active recording duration is displayed (format 00:05:12 or similar)
    expect(find.textContaining(':'), findsWidgets);

    // Wait 1 second and advance ticker
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
