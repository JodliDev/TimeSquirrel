import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' hide Table;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/database/tables.dart' show DateConverter;
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'helpers/fake_server.dart';
import 'helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;

  setUp(() {
    db = createTestDatabase();
    server = FakeServer();
  });

  /// A [SyncService] that sends its requests to [server] and is disposed after the test
  SyncService createService() {
    final service = createTestSyncService(db, server);
    addTearDown(service.dispose);
    return service;
  }

  Future<void> connect({int userId = 42, String token = 'token-abc'}) => db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: userId,
        token: token,
      );

  Future<int> insertProject(String name, {Value<DateTime> lastChange = const Value.absent()}) =>
      db.projectDao.insertProject(ProjectsCompanion.insert(name: name, color: const Color(0xFF112233), lastChange: lastChange));

  /// Names of the projects whose change was not accepted by the server yet
  Future<List<String>> projectsToUpload() async =>
      [for (final project in await db.projectDao.getEntriesToUpload()) project.name];

  /// The names of the projects that were uploaded in [body] of a sync request
  List<String> uploadedProjectNames(Map<String, dynamic> body) =>
      [for (final project in (body['updates'] as Map)['projects'] as List) project['name'] as String];

  String projectJson(String syncIdHash, String name, {DateTime? lastChange, int id = 100}) => jsonEncode({
        'id': id,
        'syncIdHash': syncIdHash,
        'name': name,
        'color': 4282550186,
        'defaultPaymentType': paymentTypeNone,
        'lastChange': (lastChange ?? DateTime(2026, 1, 1)).toIso8601String(),
        'isTeam': false,
      });

  String recordingJson(String syncIdHash, String projectHashId, {DateTime? lastChange}) => jsonEncode({
        'id': 300,
        'syncIdHash': syncIdHash,
        'projectId': projectHashId,
        'date': '2026-01-15',
        'startTime': '09:00',
        'endTime': '09:30',
        'paymentType': paymentTypeNone,
        'lastChange': (lastChange ?? DateTime(2026, 1, 1)).toIso8601String(),
        'isTeam': false,
      });

  group('uploads', () {
    test('sends only entries that need to be uploaded and marks them as uploaded', () async {
      final uploadedId = await insertProject('Uploaded Project');
      await db.projectDao.markUploaded((await db.projectDao.getProjectById(uploadedId))!);
      final project = (await db.projectDao.getProjectById(await insertProject('Project 1')))!;
      final now = DateTime.now();
      await db.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
        description: const Value('Block 1'),
        date: now,
        startTime: TimeOfDay.fromDateTime(now),
        endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
        recurrence: recurrenceNone,
        projectHashId: project.syncIdHash,
      ));
      await connect();
      await db.syncStates.updateSyncCursor(7);
      server.handler = (request) => {'cursor': 9, 'hasMore': false};

      final syncService = createService();
      final result = await syncService.sync();

      expect(result.success, true);
      expect(server.requests.single.url.toString(), 'http://testserver.com/api/sync');
      final body = server.requests.single.body;
      expect(body['userId'], 42);
      expect(body['token'], 'token-abc');
      expect(body['cursor'], 7);
      final updates = body['updates'] as Map<String, dynamic>;
      expect(uploadedProjectNames(body), ['Project 1']);
      expect((updates['projects'] as List).first, isNot(contains('needsUpload')));
      expect((updates['timeblocks'] as List).length, 1);
      // Days and times are sent as strings, independent of the time zone of the device
      final sentTimeblock = (updates['timeblocks'] as List).first as Map<String, dynamic>;
      expect(sentTimeblock['projectId'], project.syncIdHash);
      expect(sentTimeblock['date'], const DateConverter().toSql(now));
      expect(sentTimeblock['startTime'], matches(RegExp(r'^\d{2}:\d{2}$')));
      expect(sentTimeblock['endRecurrence'], isNull);
      expect(updates['recordings'], isEmpty);

      expect(await projectsToUpload(), isEmpty);
      expect(await db.timeblockDao.getEntriesToUpload(), isEmpty);
      final updatedState = (await syncService.getSyncState())!;
      expect(updatedState.syncCursor, 9);
      expect(updatedState.lastSync, isNotNull);
    });

    test('uploads all entries in batches when there are more than maxUploadEntries', () async {
      const projectCount = maxUploadEntries * 2 + 30;
      for (var i = 0; i < projectCount; i++) {
        await insertProject('Project $i');
      }
      final projectHashId = (await db.projectDao.getAllProjects()).first.syncIdHash;
      final now = DateTime.now();
      const timeblockCount = 20;
      for (var i = 0; i < timeblockCount; i++) {
        await db.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
          description: Value('Block $i'),
          date: now,
          startTime: TimeOfDay.fromDateTime(now),
          endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
          recurrence: recurrenceNone,
          projectHashId: projectHashId,
        ));
      }
      await connect();

      expect((await createService().sync()).success, true);

      final bodies = server.bodiesOf('/api/sync');
      expect(bodies.length, 3);
      for (final body in bodies) {
        final updates = body['updates'] as Map<String, dynamic>;
        expect(updates.values.fold<int>(0, (sum, list) => sum + (list as List).length), lessThanOrEqualTo(maxUploadEntries));
      }
      final uploadedProjects = bodies.expand(uploadedProjectNames).toList();
      expect(uploadedProjects.length, projectCount);
      expect(uploadedProjects.toSet().length, projectCount);
      final uploadedTimeblocks = [
        for (final body in bodies)
          for (final timeblock in (body['updates'] as Map)['timeblocks'] as List) timeblock['description'],
      ];
      expect(uploadedTimeblocks.toSet().length, timeblockCount);
      expect(await projectsToUpload(), isEmpty);
      expect(await db.timeblockDao.getEntriesToUpload(), isEmpty);
    });

    test('only uploads the entries that were not accepted when a later batch failed', () async {
      for (var i = 0; i < maxUploadEntries + 10; i++) {
        await insertProject('Project $i');
      }
      await connect();
      server.handler = (request) => server.requests.length > 1
          ? http.Response('error', 500)
          : {'cursor': 5, 'hasMore': false};

      final syncService = createService();
      expect((await syncService.sync()).success, false);
      expect(server.requests.length, 2);
      expect((await projectsToUpload()).length, 10);
      expect((await syncService.getSyncState())!.syncCursor, 5);

      server.handler = null;
      expect((await syncService.sync()).success, true);
      final retry = server.requests.last.body;
      expect(retry['cursor'], 5);
      expect(uploadedProjectNames(retry).length, 10);
      expect(await projectsToUpload(), isEmpty);
    });

    test('uploads entries again that were changed while they were uploaded', () async {
      final id = await insertProject('Before');
      await connect();
      server.handler = (request) async {
        if (server.requests.length == 1) {
          // Changed by the user while the request is sent
          await db.projectDao.updateProject((await db.projectDao.getProjectById(id))!.copyWith(name: 'During'));
        }
        return null;
      };
      final syncService = createService();

      expect((await syncService.sync()).success, true);
      expect(await projectsToUpload(), ['During']);
      expect((await db.projectDao.getProjectById(id))!.name, 'During');

      expect((await syncService.sync()).success, true);
      expect(server.bodiesOf('/api/sync').expand(uploadedProjectNames), ['Before', 'During']);
      expect(await projectsToUpload(), isEmpty);
    });

    test('marks uploaded entries without changing their lastChange', () async {
      final id = await insertProject('Project', lastChange: Value(DateTime(2026, 1, 1)));
      await db.projectDao.markUploaded((await db.projectDao.getProjectById(id))!);

      final project = (await db.projectDao.getProjectById(id))!;
      expect(project.needsUpload, false);
      expect(project.lastChange, DateTime(2026, 1, 1));
    });
  });

  group('downloads', () {
    test('requests changes from the server until it has no more', () async {
      await connect();
      server.handler = (request) {
        final page = server.requests.length;
        return {
          'updates': {'projects': [projectJson('server-proj-$page', 'Server Project $page')]},
          'cursor': page * 10,
          'hasMore': page < 3,
        };
      };

      final syncService = createService();
      expect((await syncService.sync()).success, true);

      expect(server.bodiesOf('/api/sync').map((body) => body['cursor']), [null, 10, 20]);
      expect((await db.projectDao.getAllProjects()).length, 3);
      // Entries of the server are not uploaded again
      expect(await projectsToUpload(), isEmpty);
      expect((await syncService.getSyncState())!.syncCursor, 30);
    });

    test('keeps entries that are received before their project', () async {
      await connect();
      server.handler = (request) {
        final page = server.requests.length;
        return {
          'updates': page == 1
              ? {'recordings': [recordingJson('server-rec-1', 'server-proj-1')]}
              : {'projects': [projectJson('server-proj-1', 'Late Project')]},
          'cursor': page,
          'hasMore': page == 1,
        };
      };

      expect((await createService().sync()).success, true);

      final recordings = await db.recordingDao.getAllRecordings();
      expect(recordings.map((r) => r.projectHashId), ['server-proj-1']);
      expect((await db.projectDao.getProjectBySyncIdHash('server-proj-1'))!.name, 'Late Project');
    });

    test('deletes the entries of a deleted project that was never received', () async {
      await connect();
      // Received before the project, which was deleted in the meantime
      await db.recordingDao.insertRecording(RecordingsCompanion.insert(
        projectHashId: 'deleted-project',
        date: DateTime(2026, 1, 15),
        startTime: const WallTime(hour: 9, minute: 0),
        endTime: const Value(WallTime(hour: 10, minute: 0)),
      ));
      server.handler = (request) => {
            'deletions': [
              {'tableName': 'projects', 'syncIdHash': 'deleted-project', 'deleteDate': 0, 'teamId': null},
            ],
          };

      expect((await createService().sync()).success, true);

      expect(await db.recordingDao.getAllRecordings(), isEmpty);
    });

    test('deletes the entries of a project together with the project', () async {
      final id = await insertProject('Project');
      final project = (await db.projectDao.getProjectById(id))!;
      await db.taskDao.addTask(title: 'Task', projectHashId: project.syncIdHash);

      await db.projectDao.deleteEntry(id);

      expect(await db.taskDao.getAllTasks(), isEmpty);
    });

    test('creates new entries when syncId does not exist locally', () async {
      await connect();
      final serverTime = DateTime.now();
      server.handler = (request) => {
            'updates': {
              'projects': [projectJson('server-proj-1', 'Server Project', lastChange: serverTime)],
              'timeblocks': [
                jsonEncode({
                  'id': 200,
                  'syncIdHash': 'server-tb-1',
                  'description': 'Server Timeblock',
                  'date': '2026-01-15',
                  'startTime': '09:00',
                  'endTime': '10:00',
                  'recurrence': 'none',
                  'color': 4294967295,
                  'projectId': 'server-proj-1',
                  'lastChange': serverTime.toIso8601String(),
                  'isTeam': false,
                }),
              ],
              'recordings': [recordingJson('server-rec-1', 'server-proj-1', lastChange: serverTime)],
            },
          };

      final result = await createService().sync();
      expect(result.success, true, reason: result.message);

      final projects = await db.projectDao.getAllProjects();
      expect(projects.length, 1);
      expect(projects.first.syncIdHash, 'server-proj-1');
      expect(projects.first.name, 'Server Project');

      final timeblocks = await db.timeblockDao.getAllTimeblocks();
      expect(timeblocks.length, 1);
      expect(timeblocks.first.syncIdHash, 'server-tb-1');
      expect(timeblocks.first.description, 'Server Timeblock');
      expect(timeblocks.first.date, DateTime(2026, 1, 15));
      expect(timeblocks.first.startTime, const TimeOfDay(hour: 9, minute: 0));
      expect(timeblocks.first.endTime, const TimeOfDay(hour: 10, minute: 0));

      final recordings = await db.recordingDao.getAllRecordings();
      expect(recordings.length, 1);
      expect(recordings.first.syncIdHash, 'server-rec-1');
      expect(recordings.first.endTime, const WallTime(hour: 9, minute: 30));
    });

    test('updates local entry if server lastChange is newer, dismisses if local is newer', () async {
      await connect();
      final oldTime = DateTime(2025, 1, 1, 10, 0);
      final newerTime = DateTime(2025, 1, 1, 12, 0);
      final futureTime = DateTime(2025, 1, 1, 14, 0);
      // Older than the server version, so it is updated
      await db.into(db.projects).insert(ProjectsCompanion.insert(
        name: 'Old Local Name',
        color: const Color(0xFF112233),
        syncIdHash: const Value('sync-p1'),
        lastChange: Value(oldTime),
      ));
      // Newer than the server version, so it is kept
      await db.into(db.projects).insert(ProjectsCompanion.insert(
        name: 'Newer Local Name',
        color: const Color(0xFF223344),
        syncIdHash: const Value('sync-p2'),
        lastChange: Value(futureTime),
      ));
      server.handler = (request) => {
            'updates': {
              'projects': [
                projectJson('sync-p1', 'Updated From Server', lastChange: newerTime, id: 1),
                projectJson('sync-p2', 'Old Server Should Be Dismissed', lastChange: newerTime, id: 2),
              ],
            },
          };

      expect((await createService().sync()).success, true);

      expect((await db.projectDao.getProjectBySyncIdHash('sync-p1'))!.name, 'Updated From Server');
      expect((await db.projectDao.getProjectBySyncIdHash('sync-p2'))!.name, 'Newer Local Name');
    });
  });

  group('deletions', () {
    test('sends all pending deletions and deletes them on successful sync', () async {
      final projectId = await insertProject('Project to Delete');
      final project = (await db.projectDao.getProjectById(projectId))!;
      await db.projectDao.deleteEntry(projectId);
      // Another deletion that was not sent yet
      await db.into(db.deletions).insert(DeletionsCompanion.insert(
        table: 'timeblocks',
        syncIdHash: 'old-sync-id-hash',
        deleteDate: DateTime(2026, 1, 1),
      ));
      expect((await db.select(db.deletions).get()).length, 2);
      await connect();

      expect((await createService().sync()).success, true);

      final sentDeletions = server.requests.single.body['deletions'] as List;
      expect(sentDeletions.map((d) => d['syncIdHash']), [project.syncIdHash, 'old-sync-id-hash']);
      expect(sentDeletions.first['table'], 'projects');
      expect(await db.select(db.deletions).get(), isEmpty);
    });

    test('uploads deletions in batches and keeps the ones that were not accepted', () async {
      for (var i = 0; i < maxUploadEntries + 10; i++) {
        await db.deletionDao.insertDeletion(table: 'projects', syncIdHash: 'deleted-$i');
      }
      await connect();
      server.handler = (request) => server.requests.length > 1 ? http.Response('error', 500) : null;

      expect((await createService().sync()).success, false);

      expect(server.bodiesOf('/api/sync').map((body) => (body['deletions'] as List).length), [maxUploadEntries, 10]);
      expect((await db.deletionDao.getAllDeletions()).length, 10);
    });

    test('does not delete synced deletions if sync fails', () async {
      await db.projectDao.deleteEntry(await insertProject('Project to Delete'));
      expect((await db.select(db.deletions).get()).length, 1);
      await connect();
      server.handler = (request) => const FakeServerError('serverError');

      expect((await createService().sync()).success, false);

      expect((await db.select(db.deletions).get()).length, 1);
    });
  });

  group('errors', () {
    test('removes the credentials and disables sync when the server answers with errorNoPermission', () async {
      await connect(userId: 123, token: 'valid-token');
      server.handler = (request) => const FakeServerError('errorNoPermission');
      final syncService = createService();

      final result = await syncService.sync();

      expect(result.success, false);
      expect(result.message, getAppLocalizations().errorNoPermission);
      final state = (await syncService.getSyncState())!;
      expect(state.url, 'http://testserver.com');
      expect(state.enabled, false);
      expect(state.userId, isNull);
      expect(state.token, isNull);
    });

    test('keeps the credentials when the server answers with another error', () async {
      await connect(userId: 123, token: 'valid-token');
      server.handler = (request) => const FakeServerError('someOtherError');
      final syncService = createService();

      expect((await syncService.sync()).success, false);

      final state = (await syncService.getSyncState())!;
      expect(state.userId, 123);
      expect(state.token, 'valid-token');
    });

    test('marks the cloud payment as expired when the server answers with errorPaymentExpired', () async {
      await connect();
      server.handler = (request) => const FakeServerError('errorPaymentExpired', statusCode: 402);

      final result = await createService().sync();

      expect(result.success, false);
      expect(result.message, getAppLocalizations().errorPaymentExpired);
      expect((await db.syncStates.getCloudPaymentState()).paymentExpired, true);
    });
  });

  group('createUser', () {
    test('saves the demo state of the cloud server', () async {
      final demoExpiresDate = DateTime(2026, 12, 6, 12, 30);
      server.handler = (request) => {
            'userId': 42,
            'token': 'token-abc',
            'isDemo': true,
            'demoExpiresDate': demoExpiresDate.millisecondsSinceEpoch,
          };
      final accountService = createTestAccountService(db, server);

      final credentials = await accountService.createUser('http://testserver.com');
      expect(server.paths, ['/api/user/createUser']);
      expect(credentials.payment.isDemo, true);
      expect(credentials.payment.demoExpiresDate, demoExpiresDate);

      await accountService.saveCredentials(credentials, cloudSync: true);
      final state = (await db.syncStates.getSyncState())!;
      expect(state.cloudSync, true);
      expect(state.payment?.isDemo, true);
      expect(state.payment?.demoExpiresDate, demoExpiresDate);
      expect(state.payment?.paymentExpired, false);
      expect(state.userId, 42);
      expect(state.token, 'token-abc');
    });

    test('accepts credentials without demo state from self hosted servers', () async {
      server.handler = (request) => {'userId': 42, 'token': 'token-abc'};
      final accountService = createTestAccountService(db, server);

      final credentials = await accountService.createUser('http://testserver.com/');
      expect(server.paths, ['/api/user/createUser']);
      expect(credentials.payment.isDemo, false);
      expect(credentials.payment.demoExpiresDate, isNull);

      await accountService.saveCredentials(credentials, url: 'http://testserver.com/');
      final state = (await db.syncStates.getSyncState())!;
      expect(state.url, 'http://testserver.com');
      expect(state.cloudSync, false);
      expect(state.payment, isNull);
      expect(state.userId, 42);
      expect(state.token, 'token-abc');
    });
  });

  group('scheduling and status', () {
    test('scheduleSyncForNextMinute schedules a single timer when enabled', () async {
      await connect();
      final syncService = createService();
      expect(syncService.isScheduled, false);

      await syncService.scheduleSyncToSoon();
      expect(syncService.isScheduled, true);
      // Calling again does not create another timer
      await syncService.scheduleSyncToSoon();
      expect(syncService.isScheduled, true);

      syncService.cancelScheduledSync();
      expect(syncService.isScheduled, false);
    });

    test('emits the status of syncs with the server', () async {
      await connect();
      final syncService = createService();
      final statuses = <SyncStatus>[];
      final subscription = syncService.statusStream.listen(statuses.add);
      addTearDown(subscription.cancel);

      await syncService.sync();
      server.handler = (request) => const FakeServerError('errorUnknown');
      await syncService.sync();
      await pumpEventQueue();

      expect(statuses.map((s) => s.type), [
        SyncStatusType.syncing,
        SyncStatusType.success,
        SyncStatusType.syncing,
        SyncStatusType.failed,
      ]);
      expect(statuses.last.message, getAppLocalizations().errorUnknown);
      expect(syncService.status, statuses.last);
    });

    test('emits no status when sync is disabled', () async {
      final syncService = createService();
      final statuses = <SyncStatus>[];
      final subscription = syncService.statusStream.listen(statuses.add);
      addTearDown(subscription.cancel);

      final result = await syncService.sync();
      await pumpEventQueue();

      expect(result.success, true);
      expect(statuses, isEmpty);
      expect(syncService.status, isNull);
      expect(server.requests, isEmpty);
    });
  });

  test('an entry is only inserted once if two services receive it at the same time', () async {
    await connect();
    server.handler = (request) => {
      'updates': {'projects': [projectJson('p1', 'Project')]},
      'cursor': 1,
      'hasMore': false,
    };

    final results = await Future.wait([createService().sync(), createService().sync()]);

    expect(results.map((result) => result.success), [true, true]);
    expect((await db.projectDao.getAllProjects()).map((project) => project.name), ['Project']);
  });
}
