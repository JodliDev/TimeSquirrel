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
  late String projectHashId;
  late String otherProjectHashId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    Future<String> addProject(String name, Color color) async =>
        (await database.projectDao.getProjectById(await database.projectDao.addProject(name: name, color: color)))!.syncIdHash;
    projectHashId = await addProject('Development', const Color(0xFF4CAF50));
    otherProjectHashId = await addProject('Meetings', const Color(0xFF2196F3));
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

  Future<void> addTimeblock({required String projectHashId, required bool hasFloatingNotification, String description = 'Block'}) {
    return database.timeblockDao.addTimeblock(
      description: description,
      date: now,
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 11, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projectHashId,
      hasFloatingNotification: hasFloatingNotification,
    );
  }

  test('is hidden without a recording and without an active timeblock', () async {
    expect(await readState(), isNull);
  });

  test('is hidden if the active timeblock does not have hasFloatingNotification', () async {
    await addTimeblock(projectHashId: projectHashId, hasFloatingNotification: false);
    expect(await readState(), isNull);
  });

  test('is shown for the active timeblock with hasFloatingNotification', () async {
    await addTimeblock(projectHashId: projectHashId, hasFloatingNotification: true, description: 'Coding');
    final state = await readState();
    expect(state, isNotNull);
    expect(state!.project.syncIdHash, projectHashId);
    expect(state.getDescription(), 'Coding');
    expect(state.isRecording, isFalse);
  });

  test('is shown for the recorded project while recording, regardless of timeblocks', () async {
    await addTimeblock(projectHashId: projectHashId, hasFloatingNotification: false);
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
    await addTimeblock(projectHashId: projectHashId, hasFloatingNotification: true, description: 'Coding');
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
}
