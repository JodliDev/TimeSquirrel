import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/screens/home_screen.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/widgets/event_card_tile.dart';
import 'package:time_squirrel_client/widgets/payment_form_field.dart';
import 'package:time_squirrel_client/widgets/project_autocomplete_form_field.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase database;

  setUp(() async {
    database = createTestDatabase();
    // The recording controls are in the recording tab of the home screen
    await database.settingsDao.saveString(SettingsKey.homeTab, 'recording');
  });

  /// Inserts a project and returns its syncIdHash
  Future<String> insertProject(ProjectsCompanion project) => insertTestProject(database, project);

  /// Selects the project [name] in the project field of the recording controls
  Future<void> selectProject(WidgetTester tester, String name) async {
    await tester.tap(find.byType(ProjectAutocompleteFormField));
    await tester.pumpAndSettle();
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
  }

  test('Database CRUD for Recordings table', () async {
    final now = DateTime(2026, 10, 3, 16, 30, 0);
    final projId = await insertProject(
      ProjectsCompanion.insert(name: 'Work Project', color: Colors.blue),
    );

    // Insert recording
    final recId = await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectHashId: projId,
        date: normalizeDate(now),
        startTime: WallTime.fromDateTime(now),
        endTime: const Value(null),
      ),
    );

    var all = await database.recordingDao.getAllRecordings();
    expect(all.length, 1);
    expect(all.first.id, recId);
    expect(all.first.projectHashId, projId);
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
    late String projId;

    setUp(() async {
      projId = await insertProject(
        ProjectsCompanion.insert(name: 'Work Project', color: Colors.blue),
      );
    });

    Future<Recording> insertOpenRecording(DateTime start) async {
      final id = await database.recordingDao.insertRecording(
        RecordingsCompanion.insert(
          projectHashId: projId,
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
      expect(all.every((r) => r.projectHashId == projId), isTrue);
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

  testScreen('ProjectAutocompleteFormField renders projects and supports selection', (tester) async {
    final projId = await insertProject(
      ProjectsCompanion.insert(name: 'Client Work', color: Colors.green),
    );

    await pumpScreen(tester, Scaffold(body: ProjectAutocompleteFormField(value: projId, onChanged: (_) {})), db: database);
    expect(find.text('Client Work'), findsOneWidget);
  });

  group('ProjectAutocompleteFormField', () {
    Finder textField() =>
        find.descendant(of: find.byType(ProjectAutocompleteFormField), matching: find.byType(EditableText));

    testScreen('accepts keyboard input after it was built in the hidden recording controls', (tester) async {
      await database.settingsDao.saveString(SettingsKey.homeTab, 'planning');
      await insertProject(ProjectsCompanion.insert(name: 'Alpha', color: Colors.red));
      await insertProject(ProjectsCompanion.insert(name: 'Beta', color: Colors.blue));
      await pumpScreen(tester, const HomeScreen(), db: database);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.play_circle_outline));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(textField()).readOnly, isFalse);
      expect(tester.testTextInput.isVisible, isTrue);

      // The text is reset when the field loses focus
      tester.testTextInput.enterText('Bet');
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(textField()).controller.text, 'Bet');
      FocusManager.instance.primaryFocus!.unfocus();
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(textField()).controller.text, isEmpty);
    });

    testScreen('focuses the text field when the tiny version is opened', (tester) async {
      final selected = <Project>[];
      await insertProject(ProjectsCompanion.insert(name: 'Alpha', color: Colors.red));
      await pumpScreen(
        tester,
        Scaffold(body: Center(child: ProjectAutocompleteFormField(tiny: true, onChanged: selected.add))),
        db: database,
      );
      await tester.tap(find.byIcon(Icons.work));
      await tester.pumpAndSettle();
      expect(tester.widget<EditableText>(textField()).focusNode.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.tap(find.text('Alpha').last);
      await tester.pumpAndSettle();
      expect(selected.single.name, 'Alpha');
      expect(textField(), findsNothing);
    });

    Future<List<int>> pumpField(WidgetTester tester, List<Project> selected) async {
      final ids = [
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Alpha', color: Colors.red)),
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Beta', color: Colors.blue)),
        await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Better', color: Colors.green)),
      ];
      await pumpScreen(tester, Scaffold(body: ProjectAutocompleteFormField(onChanged: selected.add)), db: database);
      return ids;
    }

    testScreen('suggests matching projects with "Add new project" last', (tester) async {
      await pumpField(tester, []);

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.pumpAndSettle();
      expect(find.byType(MenuItemButton), findsNWidgets(4));

      await tester.enterText(find.byType(ProjectAutocompleteFormField), 'bet');
      await tester.pumpAndSettle();
      final items = tester.widgetList<MenuItemButton>(find.byType(MenuItemButton)).toList();
      expect(items.length, 3);
      expect(find.descendant(of: find.byWidget(items[0]), matching: find.text('Beta')), findsOneWidget);
      expect(find.descendant(of: find.byWidget(items[1]), matching: find.text('Better')), findsOneWidget);
      expect(find.descendant(of: find.byWidget(items[2]), matching: find.text('Add new project...')), findsOneWidget);
    });

    testScreen('pressing Enter selects the first suggestion', (tester) async {
      final selected = <Project>[];
      final ids = await pumpField(tester, selected);

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.enterText(find.byType(ProjectAutocompleteFormField), 'bet');
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(selected.map((project) => project.id), [ids[1]]);
      expect(find.byType(MenuItemButton), findsNothing);
    });

    testScreen('offers team projects that were created after it was shown', (tester) async {
      await database.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');
      await database.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(createTasks: true));
      await pumpScreen(
        tester,
        const Scaffold(body: ProjectAutocompleteFormField(createTable: tasksTable)),
        db: database,
      );

      await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Team project', color: Colors.red, isTeam: const Value(true)));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.pumpAndSettle();

      expect(find.text('Team project'), findsWidgets);
    });

    testScreen('does not offer team projects that entries can not be added to', (tester) async {
      await database.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
      await database.projectDao.insertProject(ProjectsCompanion.insert(name: 'Team project', color: Colors.red, isTeam: const Value(true)));
      await pumpScreen(
        tester,
        const Scaffold(body: ProjectAutocompleteFormField(createTable: tasksTable)),
        db: database,
      );

      await tester.tap(find.byType(ProjectAutocompleteFormField));
      await tester.pumpAndSettle();

      expect(find.text('Team project'), findsNothing);
    });
  });

  testScreen('Play button starts recording and switches to stop button; Stop button stops recording',
      (tester) async {
    final projId = await insertProject(
      ProjectsCompanion.insert(name: 'Active Project', color: Colors.orange),
    );

    await pumpApp(tester, db: database);

    // Verify Play button is present
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsNothing);

    // Press Play without selecting project - should not insert
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();
    expect(await database.recordingDao.getAllRecordings(), isEmpty);

    await selectProject(tester, 'Active Project');

    // Press Play button with selected project
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();

    // Verify Recording entry created in DB
    final recordings = await database.recordingDao.getAllRecordings();
    expect(recordings.length, 1);
    expect(recordings.first.projectHashId, projId);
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
  });

  testScreen('Payment of the recording controls starts with the project defaults and cycles per tap',
      (tester) async {
    await database.projectDao.addProject(
      name: 'Paid Project',
      color: Colors.orange,
      defaultPaymentType: paymentTypeHourly,
      defaultPayment: 50,
    );

    await pumpApp(tester, db: database);

    bool paymentEnabled() => tester.widget<TextField>(
        find.descendant(of: find.byType(PaymentFormField), matching: find.byType(TextField))
    ).enabled ?? true;

    // Without project: no payment
    expect(find.byIcon(paymentTypeIcon(paymentTypeNone)), findsOneWidget);
    expect(paymentEnabled(), isFalse);

    await selectProject(tester, 'Paid Project');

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
  });

  /// The time the tests of the current activity run at, so the running timeblock and recordings do not depend on the
  /// real time (e.g. around midnight)
  final now = DateTime(2026, 5, 13, 10, 15);

  testScreen('Active timeblock pre-selects project in recording dropdown', at: now, (tester) async {
    final projId = await insertProject(ProjectsCompanion.insert(name: 'Scheduled Sprint', color: Colors.purple));
    await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      description: const Value('Current Meeting'),
      date: normalizeDate(now),
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 11, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projId,
    ));

    await pumpApp(tester, db: database);

    expect(find.text('Scheduled Sprint'), findsWidgets);
  });

  testScreen('Recordings are rendered on the right side and active recording displays duration', at: now,
      (tester) async {
    final projId = await insertProject(ProjectsCompanion.insert(name: 'Past Work', color: Colors.teal));
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projId,
      date: normalizeDate(now),
      startTime: const WallTime(hour: 8, minute: 0),
      endTime: const Value(WallTime(hour: 9, minute: 0)),
    ));
    // Running since 10:09:48
    await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: projId,
      date: normalizeDate(now),
      startTime: WallTime.fromDateTime(now.subtract(const Duration(minutes: 5, seconds: 12))),
    ));

    await pumpApp(tester, db: database);

    expect(find.byType(EventCardTile), findsNWidgets(2));
    expect(find.text('00:05:12'), findsOneWidget);

    // The duration of the running recording goes on
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('00:05:13'), findsOneWidget);
  });
}
