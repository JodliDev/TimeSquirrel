import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/floating_notification/desktop/floating_window_content.dart';
import 'package:time_squirrel_client/floating_notification/desktop/floating_window_project.dart';
import 'package:time_squirrel_client/floating_notification/desktop/project_menu.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';
import 'package:time_squirrel_client/providers/main_window_in_tray_provider.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  final now = DateTime(2026, 8, 20, 10, 30);
  late AppDatabase db;
  late String work;
  late String meetings;

  setUp(() async {
    db = createTestDatabase();
    work = await addTestProject(db, name: 'Work', color: Colors.teal);
    meetings = await addTestProject(db, name: 'Meetings', color: Colors.blue);
  });

  Future<Project> project(String hashId) async => (await db.projectDao.getProjectBySyncIdHash(hashId))!;

  Future<void> addBlock({int startHour = 10}) => db.timeblockDao.addTimeblock(
        description: 'Coding',
        date: now,
        startTime: TimeOfDay(hour: startHour, minute: 0),
        endTime: TimeOfDay(hour: startHour + 1, minute: 0),
        recurrence: recurrenceNone,
        projectHashId: work,
      );

  group('Selected project', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(overrides: [
        AppDatabase.provider.overrideWith((ref) => db),
        currentMinuteProvider.overrideWith((ref) => Stream.value(now)),
        proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
      ]);
      addTearDown(container.dispose);
      container.listen(floatingWindowStateProvider, (_, __) {});
    });

    Future<FloatingNotificationState?> readState() async {
      await pumpEventQueue();
      return container.read(floatingWindowStateProvider);
    }

    Future<void> select(String hashId) async {
      await pumpEventQueue();
      await container.read(floatingWindowProjectProvider.notifier).select(await project(hashId));
    }

    test('is used for the next recording, with the description of the timeblock', () async {
      await addBlock();
      await select(meetings);
      final state = (await readState())!;
      expect(state.project.syncIdHash, meetings);
      expect(state.isRecording, isFalse);
      expect(await db.settingsDao.loadString(SettingsKey.lastRecordingProject), meetings);

      await state.toggleRecording(db.recordingDao, now);
      final recording = (await readState())!.recording!;
      expect(recording.projectHashId, meetings);
      expect(recording.description, 'Coding');
      // The timeblock itself is not changed
      expect((await db.timeblockDao.getAllTimeblocks()).single.projectHashId, work);

      // Shows the timeblock again after the recording
      await (await readState())!.toggleRecording(db.recordingDao, now);
      expect((await readState())!.project.syncIdHash, work);
    });

    test('can be selected without a timeblock, until one starts', () async {
      expect(await readState(), isNull);
      await select(meetings);
      expect((await readState())!.project.syncIdHash, meetings);
      await addBlock();
      expect((await readState())!.project.syncIdHash, work);
    });

    test('starts recordings with the default payment of the project', () async {
      for (final hashId in [work, meetings]) {
        await db.projectDao.updateProject((await project(hashId))
            .copyWith(defaultPaymentType: paymentTypeHourly, defaultPayment: Value(hashId == work ? 30 : 50)));
      }
      await addBlock();
      await (await readState())!.toggleRecording(db.recordingDao, now);
      var recording = (await readState())!.recording!;
      expect((recording.paymentType, recording.payment), (paymentTypeHourly, 30));

      await (await readState())!.toggleRecording(db.recordingDao, now);
      await select(meetings);
      await (await readState())!.toggleRecording(db.recordingDao, now);
      recording = (await readState())!.recording!;
      expect((recording.paymentType, recording.payment), (paymentTypeHourly, 50));
    });

    test('moves the running recording, with the payment of the project', () async {
      await db.projectDao.updateProject((await project(meetings))
          .copyWith(defaultPaymentType: paymentTypeHourly, defaultPayment: const Value(50)));
      final id = await db.recordingDao.startRecording(projectHashId: work, description: 'Call', now: now);
      await select(meetings);
      expect((await readState())!.project.syncIdHash, meetings);
      final recording = (await db.recordingDao.getAllRecordings()).single;
      expect(recording.id, id);
      expect(recording.projectHashId, meetings);
      expect(recording.description, 'Call');
      expect(recording.paymentType, paymentTypeHourly);
      expect(recording.payment, 50);
      expect(recording.endTime, isNull);
      expect(recording.needsUpload, isTrue);
    });

    test('Only offers team projects that recordings can be added to', () async {
      await db.customStatement('UPDATE projects SET is_team = 1 WHERE sync_id_hash = ?', [meetings]);
      final notifier = container.read(floatingWindowProjectProvider.notifier);
      expect([for (final project in await notifier.listProjects()) project.name], ['Work']);
      await db.syncStates.saveConnection(url: 'http://server', userId: 1, token: 'token');
      await db.teamStates.saveTeam(teamId: 7, permissions: const TeamPermissions(createRecordings: true));
      expect([for (final project in await notifier.listProjects()) project.name], ['Meetings', 'Work']);
    });
  });

  testScreen('The main window can be opened while recording', at: now, (tester) async {
    setScreenSize(tester, floatingWindowSize);
    await db.recordingDao.startRecording(projectHashId: work, description: 'Call', now: now);
    var opened = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => db),
        currentMinuteProvider.overrideWith((ref) => Stream.value(now)),
        proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
      ],
      child: FloatingWindowApp(window: null, onOpenMainWindow: () => opened++),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Call'), findsOneWidget);
    expect(find.byIcon(Icons.stop), findsOneWidget);
    await tester.tap(find.byIcon(Icons.open_in_full));
    await tester.pumpAndSettle();
    expect(opened, 1);
    // The recording is still running
    expect((await db.recordingDao.getAllRecordings()).single.endTime, isNull);
    expect(tester.takeException(), isNull);
  });

  testScreen('Tapping the project opens the menu, also while nothing is active', at: now, (tester) async {
    setScreenSize(tester, floatingWindowSize);
    final selections = <String?>[];
    await tester.pumpWidget(ProviderScope(
      overrides: [
        AppDatabase.provider.overrideWith((ref) => db),
        currentMinuteProvider.overrideWith((ref) => Stream.value(now)),
        proProvider.overrideWith((ref) => Stream.value(ProState.pro)),
        showProjectMenuProvider.overrideWithValue(({required window, required projects, required selectedHashId, required onSelected}) {
          selections.add(selectedHashId);
          onSelected(projects.singleWhere((project) => project.name == (selectedHashId == null ? 'Meetings' : 'Work')));
        }),
      ],
      child: FloatingWindowApp(window: null, onOpenMainWindow: () {}),
    ));
    ProviderScope.containerOf(tester.element(find.byType(FloatingWindowContent))).read(mainWindowInTrayProvider.notifier).set(true);
    await tester.pumpAndSettle();

    await tester.tap(find.text('No active timeblock'));
    await tester.pumpAndSettle();
    expect(find.text('Meetings'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsOneWidget);

    await tester.tap(find.text('Meetings'));
    await tester.pumpAndSettle();
    expect(find.text('Work'), findsOneWidget);
    expect(selections, [null, meetings]);
    expect(tester.takeException(), isNull);
  });
}
