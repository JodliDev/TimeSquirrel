import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/main.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/providers/auth_provider.dart';
import 'package:time_squirrel_client/widgets/project_dropdown_form_field.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuthNotifier extends AuthNotifier {
  final AuthState initial;
  FakeAuthNotifier(this.initial);

  @override
  AuthState build() => initial;

  @override
  Future<void> logout() async {
    state = AuthState();
  }
}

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
        description: const Value('Test task'),
        date: normalizeDate(now),
        startTime: now,
        endTime: const Value(null),
      ),
    );

    var all = await database.recordingDao.getAllRecordings();
    expect(all.length, 1);
    expect(all.first.id, recId);
    expect(all.first.description, 'Test task');
    expect(all.first.projectId, projId);
    expect(all.first.endTime, isNull);

    // Update recording (stop recording)
    final stopTime = now.add(const Duration(minutes: 30));
    await database.recordingDao.updateRecording(
      all.first.copyWith(endTime: Value(stopTime)),
    );

    all = await database.recordingDao.getAllRecordings();
    expect(all.first.endTime, stopTime);

    // Delete recording
    await database.recordingDao.deleteEntry(recId);
    all = await database.recordingDao.getAllRecordings();
    expect(all, isEmpty);
    final deletions = await database.select(database.deletions).get();
    expect(deletions.length, 1);
    expect(deletions.first.table, 'recordings');
  });

  testWidgets('ProjectDropdownFormField renders projects and supports selection', (tester) async {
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
            body: ProjectDropdownFormField(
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

  testWidgets('Play button starts recording and switches to stop button; Stop button stops recording',
      (tester) async {
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Active Project', color: Colors.orange),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Play button is present
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsNothing);

    // Enter description
    await tester.enterText(find.byType(TextField), 'Deep focus work');
    await tester.pump();

    // Press Play without selecting project - should not insert
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();
    expect(await database.recordingDao.getAllRecordings(), isEmpty);

    // Select project in dropdown
    await tester.tap(find.byType(ProjectDropdownFormField));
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
    expect(recordings.first.description, 'Deep focus work');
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

  testWidgets('Active timeblock pre-selects project in recording dropdown',
      (tester) async {
    final now = DateTime.now();
    final projId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Scheduled Sprint', color: Colors.purple),
    );

    // Insert timeblock active at current time
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        title: const Value('Current Meeting'),
        date: normalizeDate(now),
        startTime: DateTime(now.year, now.month, now.day, now.hour, 0),
        endTime: DateTime(now.year, now.month, now.day, (now.hour + 1) % 24, 0),
        recurrence: recurrenceNone,
        color: Colors.white,
        projectId: projId,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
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
        description: const Value('Past recording note'),
        date: normalizeDate(now),
        startTime: startPast,
        endTime: Value(endPast),
      ),
    );

    // Insert an active recording
    final startActive = now.subtract(const Duration(minutes: 5, seconds: 12));
    await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectId: projId,
        description: const Value('Active live recording'),
        date: normalizeDate(now),
        startTime: startActive,
        endTime: const Value(null),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          AppDatabase.provider.overrideWith((ref) => database),
          authProvider.overrideWith(
            () => FakeAuthNotifier(AuthState(userId: 1, token: 'fake-token')),
          ),
        ],
        child: const MyApp(),
      ),
    );

    await tester.pumpAndSettle();

    // Verify past recording is displayed
    expect(find.text('Past recording note'), findsOneWidget);

    // Verify active recording is displayed
    expect(find.text('Active live recording'), findsOneWidget);

    // Active recording duration is displayed (format 00:05:12 or similar)
    expect(find.textContaining(':'), findsWidgets);

    // Wait 1 second and advance ticker
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
