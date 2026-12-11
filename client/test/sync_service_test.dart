import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart' hide Table;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/database/tables.dart' show DateConverter;
import 'package:time_squirrel_client/methods.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    final inMemory = DatabaseConnection(NativeDatabase.memory());
    db = AppDatabase.forTesting(inMemory);
  });

  tearDown(() async {
    await db.close();
  });

  group('SyncService', () {
    Future<void> connect() => db.syncStates.saveConnection(
          url: 'http://testserver.com',
          userId: 42,
          userToken: 'test-name',
          token: 'token-abc',
        );

    /// Projects whose change was not accepted by the server yet
    Future<List<String>> projectsToUpload() async =>
        [for (final project in await db.projectDao.getEntriesToUpload()) project.name];

    String projectJson(String syncIdHash, String name) => jsonEncode({
          'id': 100,
          'syncIdHash': syncIdHash,
          'name': name,
          'color': 4282550186,
          'defaultPaymentType': paymentTypeNone,
          'lastChange': DateTime(2026, 1, 1).toIso8601String(),
          'isTeam': false,
        });

    test('sends only entries that need to be uploaded and marks them as uploaded', () async {
      // 1. Create a project and timeblock, and a project that was uploaded already
      final uploadedId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Uploaded Project', color: const Color(0xFF112233)),
      );
      await db.projectDao.markUploaded((await db.projectDao.getProjectById(uploadedId))!);
      final p1Id = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project 1', color: const Color(0xFF112233)),
      );
      final project = (await db.projectDao.getProjectById(p1Id))!;

      final now = DateTime.now();
      await db.timeblockDao.insertTimeblock(
        TimeblocksCompanion.insert(
          description: const Value('Block 1'),
          date: now,
          startTime: TimeOfDay.fromDateTime(now),
          endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
          recurrence: recurrenceNone,
          projectHashId: project.syncIdHash,
        ),
      );

      await connect();
      await db.syncStates.updateSyncCursor(7);

      Map<String, dynamic>? receivedBody;

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://testserver.com/api/sync');
        expect(request.headers['content-type'], contains('application/json'));
        receivedBody = jsonDecode(request.body) as Map<String, dynamic>;

        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Synced',
            'data': {'cursor': 9, 'hasMore': false},
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);
      final result = await syncService.sync();

      expect(result.success, true);
      expect(receivedBody, isNotNull);
      expect(receivedBody!['userId'], 42);
      expect(receivedBody!['token'], 'token-abc');
      expect(receivedBody!['cursor'], 7);
      expect(receivedBody!['updates'], isA<Map<String, dynamic>>());
      final updates = receivedBody!['updates'] as Map<String, dynamic>;
      expect((updates['projects'] as List).map((p) => p['name']), ['Project 1']);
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
        await db.projectDao.insertProject(
          ProjectsCompanion.insert(name: 'Project $i', color: const Color(0xFF112233)),
        );
      }
      final projectHashId = (await db.projectDao.getAllProjects()).first.syncIdHash;
      final now = DateTime.now();
      const timeblockCount = 20;
      for (var i = 0; i < timeblockCount; i++) {
        await db.timeblockDao.insertTimeblock(
          TimeblocksCompanion.insert(
            description: Value('Block $i'),
            date: now,
            startTime: TimeOfDay.fromDateTime(now),
            endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
            recurrence: recurrenceNone,
            projectHashId: projectHashId,
          ),
        );
      }

      await connect();

      final uploadedProjects = <String>[];
      final uploadedTimeblocks = <String>[];
      var requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        final updates = body['updates'] as Map<String, dynamic>;
        expect((updates.values).fold<int>(0, (sum, list) => sum + (list as List).length),
            lessThanOrEqualTo(maxUploadEntries));
        uploadedProjects.addAll((updates['projects'] as List).map((p) => p['name'] as String));
        uploadedTimeblocks.addAll((updates['timeblocks'] as List).map((t) => t['description'] as String));
        return http.Response(jsonEncode({'success': true, 'data': null}), 200);
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      final result = await syncService.sync();

      expect(result.success, true);
      expect(requestCount, 3);
      expect(uploadedProjects.toSet().length, projectCount);
      expect(uploadedProjects.length, projectCount);
      expect(uploadedTimeblocks.toSet().length, timeblockCount);
      expect(await projectsToUpload(), isEmpty);
      expect(await db.timeblockDao.getEntriesToUpload(), isEmpty);
    });

    test('only uploads the entries that were not accepted when a later batch failed', () async {
      for (var i = 0; i < maxUploadEntries + 10; i++) {
        await db.projectDao.insertProject(
          ProjectsCompanion.insert(name: 'Project $i', color: const Color(0xFF112233)),
        );
      }
      await connect();

      var requestCount = 0;
      final failingClient = MockClient((request) async {
        requestCount++;
        if (requestCount > 1) {
          return http.Response('error', 500);
        }
        return http.Response(jsonEncode({'success': true, 'data': {'cursor': 5, 'hasMore': false}}), 200);
      });
      final failingService = SyncService(db: db, web: WebService(client: failingClient), autoInit: false);
      expect((await failingService.sync()).success, false);
      expect(requestCount, 2);
      expect((await projectsToUpload()).length, 10);
      expect((await failingService.getSyncState())!.syncCursor, 5);

      final uploadedProjects = <String>[];
      Map<String, dynamic>? receivedBody;
      final mockClient = MockClient((request) async {
        receivedBody = jsonDecode(request.body) as Map<String, dynamic>;
        uploadedProjects.addAll(((receivedBody!['updates'] as Map)['projects'] as List).map((p) => p['name'] as String));
        return http.Response(jsonEncode({'success': true, 'data': null}), 200);
      });
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      expect((await syncService.sync()).success, true);

      expect(receivedBody!['cursor'], 5);
      expect(uploadedProjects.length, 10);
      expect(await projectsToUpload(), isEmpty);
    });

    test('uploads entries again that were changed while they were uploaded', () async {
      final id = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Before', color: const Color(0xFF112233)),
      );
      await connect();

      final uploadedNames = <String>[];
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        uploadedNames.addAll(((body['updates'] as Map)['projects'] as List).map((p) => p['name'] as String));
        if (uploadedNames.length == 1) {
          // Changed by the user while the request is sent
          await db.projectDao.updateProject((await db.projectDao.getProjectById(id))!.copyWith(name: 'During'));
        }
        return http.Response(jsonEncode({'success': true, 'data': null}), 200);
      });
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);

      expect((await syncService.sync()).success, true);
      expect(await projectsToUpload(), ['During']);
      expect((await db.projectDao.getProjectById(id))!.name, 'During');

      expect((await syncService.sync()).success, true);
      expect(uploadedNames, ['Before', 'During']);
      expect(await projectsToUpload(), isEmpty);
    });

    test('marks uploaded entries without changing their lastChange', () async {
      final id = await db.projectDao.insertProject(ProjectsCompanion.insert(
        name: 'Project',
        color: const Color(0xFF112233),
        lastChange: Value(DateTime(2026, 1, 1)),
      ));
      await db.projectDao.markUploaded((await db.projectDao.getProjectById(id))!);

      final project = (await db.projectDao.getProjectById(id))!;
      expect(project.needsUpload, false);
      expect(project.lastChange, DateTime(2026, 1, 1));
    });

    test('requests changes from the server until it has no more', () async {
      await connect();

      final sentCursors = <dynamic>[];
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sentCursors.add(body['cursor']);
        final page = sentCursors.length;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'updates': {'projects': [projectJson('server-proj-$page', 'Server Project $page')]},
              'cursor': page * 10,
              'hasMore': page < 3,
            },
          }),
          200,
        );
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      expect((await syncService.sync()).success, true);

      expect(sentCursors, [null, 10, 20]);
      expect((await db.projectDao.getAllProjects()).length, 3);
      // Entries of the server are not uploaded again
      expect(await projectsToUpload(), isEmpty);
      expect((await syncService.getSyncState())!.syncCursor, 30);
    });

    test('keeps entries that are received before their project', () async {
      await connect();

      final recording = jsonEncode({
        'id': 300,
        'syncIdHash': 'server-rec-1',
        'projectId': 'server-proj-1',
        'date': '2026-01-15',
        'startTime': '09:00',
        'endTime': '09:30',
        'paymentType': paymentTypeNone,
        'lastChange': DateTime(2026, 1, 1).toIso8601String(),
        'isTeam': false,
      });
      var page = 0;
      final mockClient = MockClient((request) async {
        page++;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'updates': page == 1 ? {'recordings': [recording]} : {'projects': [projectJson('server-proj-1', 'Late Project')]},
              'cursor': page,
              'hasMore': page == 1,
            },
          }),
          200,
        );
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      expect((await syncService.sync()).success, true);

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

      final mockClient = MockClient((request) async => http.Response(
            jsonEncode({
              'success': true,
              'data': {
                'deletions': [{'tableName': 'projects', 'syncIdHash': 'deleted-project', 'deleteDate': 0, 'teamId': null}],
              },
            }),
            200,
          ));
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      expect((await syncService.sync()).success, true);

      expect(await db.recordingDao.getAllRecordings(), isEmpty);
    });

    test('deletes the entries of a project together with the project', () async {
      final id = await db.projectDao.insertProject(ProjectsCompanion.insert(name: 'Project', color: const Color(0xFF112233)));
      final project = (await db.projectDao.getProjectById(id))!;
      await db.taskDao.addTask(title: 'Task', projectHashId: project.syncIdHash);

      await db.projectDao.deleteEntry(id);

      expect(await db.taskDao.getAllTasks(), isEmpty);
    });

    test('creates new entries when syncId does not exist locally', () async {
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

      final serverTime = DateTime.now();
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'OK',
            'data': {
              'updates': {
                'projects': [
                  jsonEncode({
                    'id': 100,
                    'syncIdHash': 'server-proj-1',
                    'name': 'Server Project',
                    'color': 4282550186,
                    'defaultPaymentType': paymentTypeNone,
                    'lastChange': serverTime.toIso8601String(),
                    'isTeam': false,
                  })
                ],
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
                  })
                ],
                'recordings': [
                  jsonEncode({
                    'id': 300,
                    'syncIdHash': 'server-rec-1',
                    'projectId': 'server-proj-1',
                    'date': '2026-01-15',
                    'startTime': '09:00',
                    'endTime': '09:30',
                    'paymentType': paymentTypeNone,
                    'lastChange': serverTime.toIso8601String(),
                    'isTeam': false,
                  })
                ],
              },
            }
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);
      final result = await syncService.sync();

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
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

      final oldTime = DateTime(2025, 1, 1, 10, 0);
      final newerTime = DateTime(2025, 1, 1, 12, 0);
      final futureTime = DateTime(2025, 1, 1, 14, 0);

      // Insert project 1 (older than server -> should update)
      await db.into(db.projects).insert(
        ProjectsCompanion.insert(
          name: 'Old Local Name',
          color: const Color(0xFF112233),
          syncIdHash: const Value('sync-p1'),
          lastChange: Value(oldTime),
        ),
      );

      // Insert project 2 (newer than server -> should dismiss)
      await db.into(db.projects).insert(
        ProjectsCompanion.insert(
          name: 'Newer Local Name',
          color: const Color(0xFF223344),
          syncIdHash: const Value('sync-p2'),
          lastChange: Value(futureTime),
        ),
      );

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'updates': {
                'projects': [
                  jsonEncode({
                    'id': 1,
                    'syncIdHash': 'sync-p1',
                    'name': 'Updated From Server',
                    'color': 4282550186,
                    'defaultPaymentType': paymentTypeNone,
                    'lastChange': newerTime.toIso8601String(),
                    'isTeam': false,
                  }),
                  jsonEncode({
                    'id': 2,
                    'syncIdHash': 'sync-p2',
                    'name': 'Old Server Should Be Dismissed',
                    'color': 4282550186,
                    'defaultPaymentType': paymentTypeNone,
                    'lastChange': newerTime.toIso8601String(),
                    'isTeam': false,
                  }),
                ],
              },
            }
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);
      final result = await syncService.sync();

      expect(result.success, true);

      final p1 = await (db.select(db.projects)..where((tbl) => tbl.syncIdHash.equals('sync-p1'))).getSingle();
      expect(p1.name, 'Updated From Server');

      final p2 = await (db.select(db.projects)..where((tbl) => tbl.syncIdHash.equals('sync-p2'))).getSingle();
      expect(p2.name, 'Newer Local Name');
    });

    test('supports map of entries (Map<String, Map<String, dynamic>>) structure', () async {
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

      final serverTime = DateTime.now();
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'updates': {
                'projects': [
                  jsonEncode({
                    'id': 10,
                    'syncIdHash': 'sync-map-1',
                    'name': 'Map Project',
                    'color': 4282550186,
                    'defaultPaymentType': paymentTypeNone,
                    'lastChange': serverTime.toIso8601String(),
                    'isTeam': false,
                  })
                ]
              },
            }
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);
      final result = await syncService.sync();

      expect(result.success, true);
      final projects = await db.projectDao.getAllProjects();
      expect(projects.length, 1);
      expect(projects.first.syncIdHash, 'sync-map-1');
      expect(projects.first.name, 'Map Project');
    });

    test('scheduleSyncForNextMinute schedules timer when enabled', () async {
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

      final syncService = SyncService(db: db, autoInit: false);
      expect(syncService.isScheduled, false);

      await syncService.scheduleSyncForNextMinute();
      expect(syncService.isScheduled, true);

      // Calling again should not create duplicate timers
      await syncService.scheduleSyncForNextMinute();
      expect(syncService.isScheduled, true);

      syncService.cancelScheduledSync();
      expect(syncService.isScheduled, false);
      syncService.dispose();
    });

    test('sets token and userId to null in database when WebService throws errorNoPermission during sync', () async {
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 123,
        userToken: 'test-name',
        token: 'valid-token',
      );

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'errorNoPermission',
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);

      final result = await syncService.sync();

      expect(result.success, false);
      expect(result.message, getAppLocalizations().errorNoPermission);

      final state = await syncService.getSyncState();
      expect(state, isNotNull);
      expect(state!.url, 'http://testserver.com');
      // Sync is disabled without credentials
      expect(state.enabled, false);
      expect(state.userId, isNull);
      expect(state.token, isNull);
    });

    test('keeps token and userId when WebService throws another error during sync', () async {
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 123,
        userToken: 'test-name',
        token: 'valid-token',
      );

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'someOtherError',
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);

      final result = await syncService.sync();

      expect(result.success, false);

      final state = await syncService.getSyncState();
      expect(state, isNotNull);
      expect(state!.userId, 123);
      expect(state.token, 'valid-token');
    });

    test('sends all pending deletions and deletes them on successful sync', () async {
      // 1. Create a project and delete it
      final pId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project to Delete', color: const Color(0xFF112233)),
      );
      final p = (await db.projectDao.getProjectById(pId))!;
      await db.projectDao.deleteEntry(pId);

      // 2. Insert another deletion that was not sent yet
      await db.into(db.deletions).insert(
        DeletionsCompanion.insert(
          table: 'timeblocks',
          syncIdHash: 'old-sync-id-hash',
          deleteDate: DateTime(2026, 1, 1),
        ),
      );

      // Verify 2 deletions in db
      expect((await db.select(db.deletions).get()).length, 2);

      await connect();

      Map<String, dynamic>? receivedBody;
      final mockClient = MockClient((request) async {
        receivedBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'OK',
            'data': null,
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);

      final result = await syncService.sync();
      expect(result.success, true);
      expect(receivedBody, isNotNull);
      expect(receivedBody!['deletions'], isA<List>());

      final sentDeletions = receivedBody!['deletions'] as List;
      expect(sentDeletions.map((d) => d['syncIdHash']), [p.syncIdHash, 'old-sync-id-hash']);
      expect(sentDeletions.first['table'], 'projects');

      // The sent deletions were removed from the database
      expect(await db.select(db.deletions).get(), isEmpty);
    });

    test('uploads deletions in batches and keeps the ones that were not accepted', () async {
      for (var i = 0; i < maxUploadEntries + 10; i++) {
        await db.deletionDao.insertDeletion(table: 'projects', syncIdHash: 'deleted-$i');
      }
      await connect();

      final sentCounts = <int>[];
      final mockClient = MockClient((request) async {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        sentCounts.add((body['deletions'] as List).length);
        if (sentCounts.length > 1) {
          return http.Response('error', 500);
        }
        return http.Response(jsonEncode({'success': true, 'data': null}), 200);
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      expect((await syncService.sync()).success, false);

      expect(sentCounts, [maxUploadEntries, 10]);
      expect((await db.deletionDao.getAllDeletions()).length, 10);
    });

    test('does not delete synced deletions if sync fails', () async {
      final pId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project to Delete', color: const Color(0xFF112233)),
      );
      await db.projectDao.deleteEntry(pId);

      expect((await db.select(db.deletions).get()).length, 1);

      await connect();

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'serverError',
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);

      final result = await syncService.sync();
      expect(result.success, false);

      // Verify deletions table still contains the deletion record
      expect((await db.select(db.deletions).get()).length, 1);
    });

    SyncService createUserService(Map<String, dynamic> data) {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/createUser');
        return http.Response(jsonEncode({'success': true, 'data': data}), 200);
      });
      return SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
    }

    test('saves the demo state of the cloud server when creating a user', () async {
      final demoExpiresDate = DateTime(2026, 12, 6, 12, 30);
      final syncService = createUserService({
        'userId': 42,
        'userToken': 'test-name',
        'token': 'token-abc',
        'isDemo': true,
        'demoExpiresDate': demoExpiresDate.millisecondsSinceEpoch,
      });

      final credentials = await syncService.createUser('http://testserver.com');
      expect(credentials.payment.isDemo, true);
      expect(credentials.payment.demoExpiresDate, demoExpiresDate);

      await syncService.saveCredentials(credentials, cloudSync: true);
      final state = await syncService.getSyncState();
      expect(state!.cloudSync, true);
      expect(state.payment?.isDemo, true);
      expect(state.payment?.demoExpiresDate, demoExpiresDate);
      expect(state.payment?.paymentExpired, false);
      expect(state.userId, 42);
      expect(state.token, 'token-abc');
    });

    test('accepts credentials without demo state from self hosted servers', () async {
      final syncService = createUserService({
        'userId': 42,
        'userToken': 'test-name',
        'token': 'token-abc',
      });

      final credentials = await syncService.createUser('http://testserver.com/');
      expect(credentials.payment.isDemo, false);
      expect(credentials.payment.demoExpiresDate, isNull);

      await syncService.saveCredentials(credentials, url: 'http://testserver.com/');
      final state = await syncService.getSyncState();
      expect(state!.url, 'http://testserver.com');
      expect(state.cloudSync, false);
      expect(state.payment, isNull);
      expect(state.userId, 42);
      expect(state.token, 'token-abc');
    });

    test('marks the cloud payment as expired when the server responds with errorPaymentExpired', () async {
      await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, userToken: 'name', token: 'token');
      final mockClient = MockClient((request) async {
        return http.Response(jsonEncode({'success': false, 'message': 'errorPaymentExpired'}), 402);
      });
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);

      final result = await syncService.sync();

      expect(result.success, false);
      expect(result.message, getAppLocalizations().errorPaymentExpired);
      expect((await db.syncStates.getCloudPaymentState()).paymentExpired, true);
    });

    test('emits the status of syncs with the server', () async {
      await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, userToken: 'name', token: 'token');
      var fail = false;
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode(fail ? {'success': false, 'message': 'errorUnknown'} : {'success': true, 'data': null}),
          200,
        );
      });
      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      final statuses = <SyncStatus>[];
      final subscription = syncService.statusStream.listen(statuses.add);

      await syncService.sync();
      fail = true;
      await syncService.sync();
      await Future<void>.delayed(Duration.zero);

      expect(statuses.map((s) => s.type), [
        SyncStatusType.syncing,
        SyncStatusType.success,
        SyncStatusType.syncing,
        SyncStatusType.failed,
      ]);
      expect(statuses.last.message, getAppLocalizations().errorUnknown);
      expect(syncService.status, statuses.last);

      await subscription.cancel();
      syncService.dispose();
    });

    test('emits no status when sync is disabled', () async {
      final syncService = SyncService(db: db, autoInit: false);
      final statuses = <SyncStatus>[];
      final subscription = syncService.statusStream.listen(statuses.add);

      final result = await syncService.sync();
      await Future<void>.delayed(Duration.zero);

      expect(result.success, true);
      expect(statuses, isEmpty);
      expect(syncService.status, isNull);

      await subscription.cancel();
      syncService.dispose();
    });
  });
}
