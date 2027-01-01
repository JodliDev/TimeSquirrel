import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/floating_notification/floating_notification_provider.dart';
import 'package:time_squirrel_client/floating_notification/mobile/mobile_notifications.dart';
import 'package:time_squirrel_client/home_widgets/home_widget_data.dart';
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'helpers/fake_server.dart';
import 'helpers/test_database.dart';

/// The buttons of the floating notification and the home screen widgets, while another device changed something
void main() {
  // In the past, as changes of the other device are only received if they are newer than the local ones
  final now = DateTime(2026, 8, 20, 10, 30);
  final later = now.add(const Duration(hours: 1));
  late AppDatabase db;
  late FakeServer server;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    server = FakeServer();
    projectHashId = await addTestProject(db, name: 'Development', color: Colors.green);
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');
  });

  Future<void> sync() async {
    final service = createTestSyncService(db, server);
    await withClock(Clock.fixed(later), service.sync);
    service.dispose();
  }

  Future<List<Recording>> recordings() => db.recordingDao.getAllRecordings();

  Future<Recording> startRecording([DateTime? time]) async {
    await db.recordingDao.startRecording(projectHashId: projectHashId, now: time ?? now);
    return (await recordings()).single;
  }

  /// The next sync receives [recording] from another device
  void receive(Recording recording) {
    final json = recording.copyWith(lastChange: DateTime.now().add(const Duration(minutes: 1))).toJson()..remove('needsUpload');
    server.handler = (_) => {
          'updates': {
            'recordings': [jsonEncode(json)],
          },
        };
  }

  /// A recording of another device that this device does not know yet
  Future<Recording> remoteRecording() async {
    final recording = await startRecording();
    await db.recordingDao.silentlyDeleteEntryBySyncIdHash(recording.syncIdHash);
    return recording;
  }

  String payload({Recording? recording}) => [now.millisecondsSinceEpoch, projectHashId, recording?.id ?? '', ''].join('|');

  Uri widgetUri(String action) => Uri(
        scheme: homeWidgetScheme,
        host: homeWidgetToggleRecordingHost,
        queryParameters: {'action': action, 'project': projectHashId},
      );

  for (final isWidget in [false, true]) {
    group(isWidget ? 'widget' : 'floating notification', () {
      Future<void> tapStop(Recording recording, [DateTime? time]) => isWidget
          ? handleHomeWidgetAction(db, widgetUri('stop'), time ?? later, sync)
          : handleFloatingNotificationButton(db, payload(recording: recording), time ?? later, sync);
      Future<void> tapStart() => isWidget
          ? handleHomeWidgetAction(db, widgetUri('start'), later, sync)
          : handleFloatingNotificationButton(db, payload(), later, sync);

      test('starts a recording with the default payment of the project', () async {
        final project = (await db.projectDao.getProjectBySyncIdHash(projectHashId))!;
        await db.projectDao.updateProject(project.copyWith(defaultPaymentType: paymentTypeHourly, defaultPayment: const Value(50)));
        await tapStart();
        final recording = (await recordings()).single;
        expect((recording.paymentType, recording.payment), (paymentTypeHourly, 50));
      });

      test('stops the recording at the time of the tap', () async {
        await tapStop(await startRecording());
        expect(server.requests, hasLength(1));
        expect((await recordings()).single.endTime, WallTime.fromDateTime(later));
      });

      test('stops the recording if the server can not be reached', () async {
        server.handler = (_) => throw http.ClientException('offline');
        await tapStop(await startRecording());
        expect((await recordings()).single.endTime, WallTime.fromDateTime(later));
      });

      test('keeps the end of a recording that was stopped on another device', () async {
        final recording = await startRecording();
        const end = WallTime(hour: 10, minute: 40);
        receive(recording.copyWith(endTime: const Value(end)));
        await tapStop(recording);
        // No new recording was started either
        expect((await recordings()).single.endTime, end);
      });

      test('does not stop another recording that was started on another device', () async {
        final recording = await startRecording();
        final other = recording.copyWith(syncIdHash: 'other', startTime: const WallTime(hour: 11, minute: 0));
        final stopped = recording.copyWith(endTime: const Value(WallTime(hour: 10, minute: 40)));
        final change = DateTime.now().add(const Duration(minutes: 1));
        server.handler = (_) => {
              'updates': {
                'recordings': [for (final r in [stopped, other]) jsonEncode(r.copyWith(lastChange: change).toJson())],
              },
            };
        await tapStop(recording);
        expect({for (final r in await recordings()) r.syncIdHash: r.endTime}, {
          recording.syncIdHash: const WallTime(hour: 10, minute: 40),
          'other': null,
        });
      });

      test('starts a recording if nothing is running', () async {
        await tapStart();
        final recording = (await recordings()).single;
        expect(recording.startTime, WallTime.fromDateTime(later));
        expect(recording.endTime, isNull);
      });

      test('does not start a second recording if another device started one', () async {
        final remote = await remoteRecording();
        receive(remote);
        await tapStart();
        expect((await recordings()).single.startTime, remote.startTime);
        expect((await recordings()).single.endTime, isNull);
      });

      test('stops a recording that is running since yesterday', () async {
        final recording = await startRecording(now.subtract(const Duration(days: 1)));
        await tapStop(recording);
        expect({for (final r in await recordings()) r.date.day: r.endTime}, {
          19: lastWallTime,
          20: WallTime.fromDateTime(later),
        });
      });

      test('keeps the end of a recording that was stopped on another device yesterday', () async {
        final recording = await startRecording(now.subtract(const Duration(days: 1)));
        const end = WallTime(hour: 23, minute: 0);
        receive(recording.copyWith(endTime: const Value(end)));
        await tapStop(recording);
        expect((await recordings()).single.endTime, end);
      });

      test('does nothing if the button is still shown after the recording was stopped', () async {
        final recording = await startRecording();
        await tapStop(recording);
        await tapStop(recording, later.add(const Duration(minutes: 5)));
        expect((await recordings()).single.endTime, WallTime.fromDateTime(later));
      });
    });
  }

  test('starts the recording of the timeblock of the notification', () async {
    await db.timeblockDao.addTimeblock(
      description: 'Standup',
      date: now,
      startTime: const TimeOfDay(hour: 10, minute: 0),
      endTime: const TimeOfDay(hour: 12, minute: 0),
      recurrence: recurrenceNone,
      projectHashId: projectHashId,
    );
    final state = (await getActiveNotification(now: now, db: db))!;
    await handleFloatingNotificationButton(db, floatingNotificationKey(state), now, sync);
    expect((await recordings()).single.description, 'Standup');
  });
}
