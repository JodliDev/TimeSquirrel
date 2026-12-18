import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/home_widgets/home_widget_data.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'helpers/test_database.dart';

void main() {
  final now = DateTime(2026, 8, 20, 10, 30);
  final l10n = lookupAppLocalizations(const Locale('en'));
  late AppDatabase database;
  late String projectHashId;
  late String otherProjectHashId;

  setUp(() async {
    database = createTestDatabase();
    projectHashId = await addTestProject(database, name: 'Development', color: const Color(0xFF4CAF50));
    otherProjectHashId = await addTestProject(database, name: 'Meetings', color: const Color(0xFF2196F3));
  });

  Future<void> addTimeblock({String? projectHashId, String description = 'Block', int startHour = 10, int endHour = 11}) {
    return database.timeblockDao.addTimeblock(
      description: description,
      date: now,
      startTime: TimeOfDay(hour: startHour, minute: 0),
      endTime: TimeOfDay(hour: endHour, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projectHashId ?? otherProjectHashId,
    );
  }

  Uri toggleRecording([String? projectHashId]) => Uri(
    scheme: homeWidgetScheme,
    host: homeWidgetToggleRecordingHost,
    queryParameters: projectHashId == null ? null : {'project': projectHashId},
  );

  group('snapshot', () {
    test('contains the projects sorted by name with their tasks', () async {
      await database.taskDao.addTask(title: 'Write tests', projectHashId: projectHashId);
      await database.projectDao.addProject(name: 'admin', color: const Color(0xFF000000));

      final snapshot = await buildHomeWidgetSnapshot(database, l10n, now);
      final projects = snapshot['projects'] as List;
      expect(projects.map((project) => project['name']), ['admin', 'Development', 'Meetings']);
      final tasks = projects[1]['tasks'] as List;
      expect(tasks.single['title'], 'Write tests');
      expect(tasks.single['done'], isFalse);
      expect(tasks.single['canEdit'], isTrue);
      expect(projects[1]['color'], 0xFF4CAF50);
      expect(projects[1]['canStart'], isTrue);
    });

    test('contains the running recording', () async {
      await database.recordingDao.startRecording(
        projectHashId: projectHashId,
        description: 'Coding',
        paymentType: paymentTypeHourly,
        payment: 50,
        now: now,
      );

      final recording = (await buildHomeWidgetSnapshot(database, l10n, now))['recording'] as Map;
      expect(recording['project'], projectHashId);
      expect(recording['description'], 'Coding');
      expect(recording['payment'], 'Hourly rate: 50');
      expect(recording['start'], now.millisecondsSinceEpoch);
      expect(recording['canStop'], isTrue);
    });

    test('contains only the timeblocks that did not end yet', () async {
      await addTimeblock(startHour: 8, endHour: 9, description: 'Over');
      await addTimeblock(startHour: 10, endHour: 11, description: 'Active');
      await addTimeblock(startHour: 14, endHour: 15, description: 'Later');

      final snapshot = await buildHomeWidgetSnapshot(database, l10n, now);
      expect((snapshot['timeblocks'] as List).map((block) => block['description']), ['Active', 'Later']);
      final updateTimes = homeWidgetUpdateTimes(snapshot, now);
      expect(updateTimes.take(3), [DateTime(2026, 8, 20, 11), DateTime(2026, 8, 20, 14), DateTime(2026, 8, 20, 15)]);
      expect(updateTimes, contains(DateTime(2026, 8, 21)));
    });

    test('contains the project that was selected last in the recording controls, if it still exists', () async {
      expect((await buildHomeWidgetSnapshot(database, l10n, now))['lastSelectedProject'], isNull);

      await database.settingsDao.saveString(SettingsKey.lastRecordingProject, projectHashId);
      expect((await buildHomeWidgetSnapshot(database, l10n, now))['lastSelectedProject'], projectHashId);

      await database.settingsDao.saveString(SettingsKey.lastRecordingProject, 'deleted');
      expect((await buildHomeWidgetSnapshot(database, l10n, now))['lastSelectedProject'], isNull);
    });
  });

  group('toggle recording', () {
    test('starts a recording for the chosen project with its default payment', () async {
      final project = (await database.projectDao.getProjectBySyncIdHash(projectHashId))!;
      await database.projectDao.updateProject(project.copyWith(defaultPaymentType: paymentTypePerTask, defaultPayment: const Value(20)));
      await addTimeblock(description: 'Standup');

      expect(await handleHomeWidgetAction(database, toggleRecording(projectHashId), now), isTrue);

      final recording = (await database.recordingDao.getAllRecordings()).single;
      expect(recording.projectHashId, projectHashId);
      expect(recording.endTime, isNull);
      // The active timeblock belongs to another project
      expect(recording.description, isNull);
      expect(recording.paymentType, paymentTypePerTask);
      expect(recording.payment, 20);
    });

    test('starts a recording for the active timeblock without a chosen project', () async {
      await addTimeblock(description: 'Standup');

      await handleHomeWidgetAction(database, toggleRecording(), now);

      final recording = (await database.recordingDao.getAllRecordings()).single;
      expect(recording.projectHashId, otherProjectHashId);
      expect(recording.description, 'Standup');
    });

    test('starts a recording for the project selected last without a chosen project and active timeblock', () async {
      await database.settingsDao.saveString(SettingsKey.lastRecordingProject, projectHashId);

      await handleHomeWidgetAction(database, toggleRecording(), now);
      expect((await database.recordingDao.getAllRecordings()).single.projectHashId, projectHashId);
    });

    test('prefers the active timeblock to the project selected last', () async {
      await database.settingsDao.saveString(SettingsKey.lastRecordingProject, projectHashId);
      await addTimeblock(description: 'Standup');

      await handleHomeWidgetAction(database, toggleRecording(), now);
      expect((await database.recordingDao.getAllRecordings()).single.projectHashId, otherProjectHashId);
    });

    test('does nothing without a chosen project, an active timeblock and a project selected last', () async {
      await handleHomeWidgetAction(database, toggleRecording(), now);
      expect(await database.recordingDao.getAllRecordings(), isEmpty);
    });

    test('stops the running recording, also if the widget shows another project', () async {
      await database.recordingDao.startRecording(projectHashId: otherProjectHashId, now: now);

      await handleHomeWidgetAction(database, toggleRecording(projectHashId), now.add(const Duration(minutes: 5)));

      final recording = (await database.recordingDao.getAllRecordings()).single;
      expect(recording.projectHashId, otherProjectHashId);
      expect(recording.endTime, const WallTime(hour: 10, minute: 35));
    });
  });

  test('toggle task marks the task as done and not done', () async {
    await database.taskDao.addTask(title: 'Write tests', projectHashId: projectHashId);
    final task = (await database.taskDao.getAllTasks()).single;
    final uri = Uri(scheme: homeWidgetScheme, host: homeWidgetToggleTaskHost, queryParameters: {'task': task.syncIdHash});

    await handleHomeWidgetAction(database, uri, now);
    expect((await database.taskDao.getAllTasks()).single.isDone, isTrue);
    await handleHomeWidgetAction(database, uri, now);
    expect((await database.taskDao.getAllTasks()).single.isDone, isFalse);
  });

  test('ignores unknown actions', () async {
    expect(await handleHomeWidgetAction(database, Uri.parse('other://toggleRecording'), now), isFalse);
    expect(await handleHomeWidgetAction(database, homeWidgetOpenUri(projectHashId), now), isFalse);
  });
}
