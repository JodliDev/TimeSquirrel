import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';

void main() {
  final now = DateTime(2026, 8, 20, 10, 30);
  late AppDatabase database;
  late ProviderContainer container;
  late int projectId;
  late int otherProjectId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    projectId = await database.projectDao.addProject(name: 'Development', color: const Color(0xFF4CAF50));
    otherProjectId = await database.projectDao.addProject(name: 'Meetings', color: const Color(0xFF2196F3));
    container = ProviderContainer(overrides: [
      AppDatabase.provider.overrideWith((ref) => database),
      currentMinuteProvider.overrideWith((ref) => Stream.value(now)),
    ]);
    container.listen(floatingNotificationStateProvider, (_, __) {});
  });

  tearDown(() async {
    container.dispose();
    await database.close();
  });

  Future<FloatingNotificationState?> readState() async {
    await pumpEventQueue();
    return container.read(floatingNotificationStateProvider);
  }

  Future<void> addTimeblock({required int projectId, required bool hasFloatingNotification, String description = 'Block'}) {
    return database.timeblockDao.addTimeblock(
      description: description,
      date: now,
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 11, minute: 0),
      recurrence: recurrenceNone,
      projectId: projectId,
      hasFloatingNotification: hasFloatingNotification,
    );
  }

  test('is hidden without a recording and without an active timeblock', () async {
    expect(await readState(), isNull);
  });

  test('is hidden if the active timeblock does not have hasFloatingNotification', () async {
    await addTimeblock(projectId: projectId, hasFloatingNotification: false);
    expect(await readState(), isNull);
  });

  test('is shown for the active timeblock with hasFloatingNotification', () async {
    await addTimeblock(projectId: projectId, hasFloatingNotification: true, description: 'Coding');
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.project.id, projectId);
    expect(state.description, 'Coding');
    expect(state.isRecording, isFalse);
  });

  test('is shown for the recorded project while recording, regardless of timeblocks', () async {
    await addTimeblock(projectId: projectId, hasFloatingNotification: false);
    await database.recordingDao.startRecording(projectId: otherProjectId, description: 'Standup', now: now);
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.project.id, otherProjectId);
    expect(state.description, 'Standup');
    expect(state.isRecording, isTrue);
  });

  test('toggleRecording starts a recording for the timeblock and stops it again', () async {
    await addTimeblock(projectId: projectId, hasFloatingNotification: true, description: 'Coding');
    await (await readState())!.toggleRecording(database.recordingDao, now);

    final recordingState = await readState();
    expect(recordingState!.isRecording, isTrue);
    expect(recordingState.recording!.projectId, projectId);
    expect(recordingState.recording!.description, 'Coding');

    await recordingState.toggleRecording(database.recordingDao, now.add(const Duration(minutes: 15)));
    final recordings = await database.recordingDao.getAllRecordings();
    expect(recordings, hasLength(1));
    expect(recordings.single.endTime, isNotNull);
  });

  group('loadNextFloatingNotificationChange', () {
    test('is null without timeblocks with hasFloatingNotification', () async {
      await addTimeblock(projectId: projectId, hasFloatingNotification: false);
      expect(await loadNextFloatingNotificationChange(database, now), isNull);
    });

    test('is the end of the active timeblock', () async {
      await addTimeblock(projectId: projectId, hasFloatingNotification: true);
      expect(await loadNextFloatingNotificationChange(database, now), DateTime(2026, 8, 20, 11, 0));
    });

    test('includes other timeblocks of a day with a floating notification', () async {
      await addTimeblock(projectId: projectId, hasFloatingNotification: true);
      await database.timeblockDao.addTimeblock(
        description: 'Short',
        date: now,
        startTime: const TimeOfDay(hour: 10, minute: 40),
        endTime: const TimeOfDay(hour: 10, minute: 50),
        recurrence: recurrenceNone,
        projectId: otherProjectId,
      );
      expect(await loadNextFloatingNotificationChange(database, now), DateTime(2026, 8, 20, 10, 40));
    });

    test('is the start of a recurring timeblock on a following day', () async {
      await database.timeblockDao.addTimeblock(
        description: 'Daily',
        date: DateTime(2026, 8, 10),
        startTime: const TimeOfDay(hour: 8, minute: 0),
        endTime: const TimeOfDay(hour: 9, minute: 0),
        recurrence: recurrenceDaily,
        projectId: projectId,
        hasFloatingNotification: true,
      );
      expect(await loadNextFloatingNotificationChange(database, now), DateTime(2026, 8, 21, 8, 0));
    });

    test('is the end of the day for a timeblock ending at midnight', () async {
      await database.timeblockDao.addTimeblock(
        description: 'Evening',
        date: now,
        startTime: const TimeOfDay(hour: 22, minute: 0),
        endTime: const TimeOfDay(hour: 0, minute: 0),
        recurrence: recurrenceNone,
        projectId: projectId,
        hasFloatingNotification: true,
      );
      expect(await loadNextFloatingNotificationChange(database, DateTime(2026, 8, 20, 23, 0)), DateTime(2026, 8, 21));
    });
  });

  group('loadUpcomingFloatingNotifications', () {
    test('ignores the active timeblock and timeblocks without hasFloatingNotification', () async {
      await addTimeblock(projectId: projectId, hasFloatingNotification: true);
      await database.timeblockDao.addTimeblock(
        description: 'Later',
        date: now,
        startTime: const TimeOfDay(hour: 14, minute: 0),
        endTime: const TimeOfDay(hour: 15, minute: 0),
        recurrence: recurrenceNone,
        projectId: otherProjectId,
      );
      expect(await loadUpcomingFloatingNotifications(database, now), isEmpty);
    });

    test('contains the starts of recurring timeblocks with their project and description', () async {
      await database.timeblockDao.addTimeblock(
        description: 'Daily',
        date: DateTime(2026, 8, 10),
        startTime: const TimeOfDay(hour: 8, minute: 0),
        endTime: const TimeOfDay(hour: 9, minute: 0),
        recurrence: recurrenceDaily,
        projectId: projectId,
        hasFloatingNotification: true,
      );
      final upcoming = await loadUpcomingFloatingNotifications(database, now, lookAhead: 2);
      expect(upcoming.map((notification) => notification.time), [DateTime(2026, 8, 21, 8, 0), DateTime(2026, 8, 22, 8, 0)]);
      expect(upcoming.first.state.project.id, projectId);
      expect(upcoming.first.state.description, 'Daily');
      expect(upcoming.first.state.isRecording, isFalse);
    });

    test('contains a timeblock when it becomes active, not when it starts during an earlier timeblock', () async {
      await database.timeblockDao.addTimeblock(
        description: 'Earlier',
        date: now,
        startTime: const TimeOfDay(hour: 10, minute: 40),
        endTime: const TimeOfDay(hour: 11, minute: 10),
        recurrence: recurrenceNone,
        projectId: otherProjectId,
      );
      await database.timeblockDao.addTimeblock(
        description: 'Overlapping',
        date: now,
        startTime: const TimeOfDay(hour: 10, minute: 50),
        endTime: const TimeOfDay(hour: 12, minute: 0),
        recurrence: recurrenceNone,
        projectId: projectId,
        hasFloatingNotification: true,
      );
      final upcoming = await loadUpcomingFloatingNotifications(database, now);
      expect(upcoming.map((notification) => notification.time), [DateTime(2026, 8, 20, 11, 10)]);
    });

    test('is limited to limit notifications', () async {
      await database.timeblockDao.addTimeblock(
        description: 'Daily',
        date: DateTime(2026, 8, 10),
        startTime: const TimeOfDay(hour: 8, minute: 0),
        endTime: const TimeOfDay(hour: 9, minute: 0),
        recurrence: recurrenceDaily,
        projectId: projectId,
        hasFloatingNotification: true,
      );
      expect(await loadUpcomingFloatingNotifications(database, now, limit: 3), hasLength(3));
    });
  });
}
