import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';
import 'package:time_squirrel_client/providers/hide_floating_notification_provider.dart';
import 'package:time_squirrel_client/providers/main_window_in_tray_provider.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';

import 'helpers/test_database.dart';

void main() {
  final now = DateTime(2026, 8, 20, 10, 30);
  late AppDatabase database;
  late ProviderContainer container;
  late String projectHashId;
  late String otherProjectHashId;
  var proState = ProState.pro;

  setUp(() async {
    proState = ProState.pro;
    database = createTestDatabase();
    projectHashId = await addTestProject(database, name: 'Development', color: const Color(0xFF4CAF50));
    otherProjectHashId = await addTestProject(database, name: 'Meetings', color: const Color(0xFF2196F3));
    container = ProviderContainer(overrides: [
      AppDatabase.provider.overrideWith((ref) => database),
      currentMinuteProvider.overrideWith((ref) => Stream.value(now)),
      proProvider.overrideWith((ref) => Stream.value(proState)),
    ]);
    // Disposed before the database is closed
    addTearDown(container.dispose);
    container.listen(floatingNotificationStateProvider, (_, __) {});
  });

  Future<FloatingNotificationState?> readState() async {
    await pumpEventQueue();
    return container.read(floatingNotificationStateProvider);
  }

  Future<void> addTimeblock({
    required String projectHashId,
    String description = 'Block',
    DateTime? date,
    TimeOfDay startTime = const TimeOfDay(hour: 10, minute: 0),
    TimeOfDay endTime = const TimeOfDay(hour: 11, minute: 0),
    String recurrence = recurrenceNone,
  }) {
    return database.timeblockDao.addTimeblock(
      description: description,
      date: date ?? now,
      startTime: startTime,
      endTime: endTime,
      recurrence: recurrence,
      projectHashId: projectHashId,
    );
  }

  test('is hidden without a recording and without an active timeblock', () async {
    expect(await readState(), isNull);
  });

  test('is shown for the active timeblock', () async {
    await addTimeblock(projectHashId: projectHashId, description: 'Coding');
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.project.syncIdHash, projectHashId);
    expect(state.getDescription(), 'Coding');
    expect(state.isRecording, isFalse);
  });

  test('is shown for the recorded project while recording, regardless of timeblocks', () async {
    await addTimeblock(projectHashId: projectHashId);
    await database.recordingDao.startRecording(projectHashId: otherProjectHashId, description: 'Standup', now: now);
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.project.syncIdHash, otherProjectHashId);
    expect(state.getDescription(), 'Standup');
    expect(state.isRecording, isTrue);
  });

  test('is shown right away for a recording started after the start of the current minute', () async {
    await database.recordingDao.startRecording(projectHashId: projectHashId, now: now.add(const Duration(seconds: 30)));
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.isRecording, isTrue);
  });

  test('toggleRecording starts a recording for the timeblock and stops it again', () async {
    await addTimeblock(projectHashId: projectHashId, description: 'Coding');
    await (await readState())!.toggleRecording(database.recordingDao, now);

    final recordingState = await readState();
    expect(recordingState!.isRecording, isTrue);
    expect(recordingState.recording!.projectHashId, projectHashId);
    expect(recordingState.recording!.description, 'Coding');

    await recordingState.toggleRecording(database.recordingDao, now.add(const Duration(minutes: 15)));
    final recordings = await database.recordingDao.getAllRecordings();
    expect(recordings, hasLength(1));
    expect(recordings.single.endTime, isNotNull);
  });

  test('ends with its timeblock, but not while recording', () async {
    await addTimeblock(projectHashId: projectHashId);
    expect((await readState())!.getEndDate(), DateTime(2026, 8, 20, 11, 0));

    await database.recordingDao.startRecording(projectHashId: projectHashId, now: now);
    expect((await readState())!.getEndDate(), isNull);
  });

  group('hideFloatingNotification', () {
    Future<void> hide(bool value) => database.settingsDao.saveBool(SettingsKey.hideFloatingNotification, value);

    test('hides timeblocks and recordings', () async {
      await hide(true);
      await addTimeblock(projectHashId: projectHashId);
      expect(await readState(), isNull);

      await database.recordingDao.startRecording(projectHashId: projectHashId, now: now);
      expect(await readState(), isNull);

      await container.read(hideFloatingNotificationProvider.notifier).set(false);
      expect((await readState())!.isRecording, isTrue);
    });

    test('is always on while pro features are locked', () async {
      proState = ProState.free;
      container.invalidate(proProvider);
      await addTimeblock(projectHashId: projectHashId);
      expect(await readState(), isNull);
      await database.recordingDao.startRecording(projectHashId: projectHashId, now: now);
      expect(await readState(), isNull);
    });

    test('is only off during the demo period or with a purchase, without Riverpod', () async {
      await database.settingsDao.saveEncryptedInt(SettingsKey.existsSince, DateTime.now().millisecondsSinceEpoch);
      expect(await loadHideFloatingNotification(database), isFalse);

      await hide(true);
      expect(await loadHideFloatingNotification(database), isTrue);

      // The demo period expired without a purchase
      await hide(false);
      await database.settingsDao.saveEncryptedInt(SettingsKey.existsSince, 0);
      expect(await loadHideFloatingNotification(database), isTrue);
    });
  });

  test('the floating window is always shown while the main window is in the tray, unless it is hidden', () async {
    container.listen(showFloatingWindowProvider, (_, __) {});
    Future<bool> isShown() async {
      await pumpEventQueue();
      return container.read(showFloatingWindowProvider);
    }

    final inTray = container.read(mainWindowInTrayProvider.notifier);
    expect(await isShown(), isFalse);
    inTray.set(true);
    expect(await isShown(), isTrue);
    await container.read(hideFloatingNotificationProvider.notifier).set(true);
    expect(await isShown(), isFalse);
    await container.read(hideFloatingNotificationProvider.notifier).set(false);
    inTray.set(false);
    expect(await isShown(), isFalse);

    // Also shown next to the main window while a timeblock is active
    await addTimeblock(projectHashId: projectHashId);
    expect(await isShown(), isTrue);
  });

  test('is shown for later occurrences of recurring timeblocks', () async {
    await addTimeblock(
      projectHashId: projectHashId,
      date: DateTime(now.year, now.month, now.day - 7),
      recurrence: recurrenceWeekly,
    );
    expect((await readState())!.timeblock, isNotNull);
    expect((await getActiveNotification(now: now, db: database))!.timeblock, isNotNull);

    // Excluded days are not shown
    final block = (await database.timeblockDao.getAllTimeblocks()).single;
    await database.timeblockDao.addExceptionDate(block, now);
    expect(await readState(), isNull);
    expect(await getActiveNotification(now: now, db: database), isNull);
  });

  group('nextFloatingNotificationChange', () {
    test('is null without timeblocks', () async {
      expect(await nextFloatingNotificationChange(database, now), isNull);
    });

    test('is the end of the active timeblock', () async {
      await addTimeblock(projectHashId: projectHashId);
      await addTimeblock(
        projectHashId: otherProjectHashId,
        startTime: const TimeOfDay(hour: 14, minute: 0),
        endTime: const TimeOfDay(hour: 15, minute: 0),
      );
      expect(await nextFloatingNotificationChange(database, now), DateTime(2026, 8, 20, 11, 0));
    });

    test('is the start of the next of several timeblocks later today', () async {
      for (final hour in [15, 12, 13]) {
        await addTimeblock(
          projectHashId: projectHashId,
          startTime: TimeOfDay(hour: hour, minute: 0),
          endTime: TimeOfDay(hour: hour, minute: 30),
        );
      }
      expect(await nextFloatingNotificationChange(database, now), DateTime(2026, 8, 20, 12, 0));
    });

    test('finds a recurring timeblock on a later day', () async {
      await addTimeblock(
        projectHashId: projectHashId,
        date: DateTime(2026, 8, 10),
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        recurrence: recurrenceWeekly,
      );
      // 2026-08-10 is a Monday, the next one after 2026-08-20 is 2026-08-24
      expect(await nextFloatingNotificationChange(database, now), DateTime(2026, 8, 24, 9, 0));
    });
  });
}
