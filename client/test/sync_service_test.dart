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
    test('sends only entries with lastChange after lastSync', () async {
      // 1. Create a project and timeblock
      final p1Id = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project 1', color: const Color(0xFF112233)),
      );
      (await db.projectDao.getAllProjects()).first;

      final now = DateTime.now();
      await db.timeblockDao.insertTimeblock(
        TimeblocksCompanion.insert(
          description: const Value('Block 1'),
          date: now,
          startTime: TimeOfDay.fromDateTime(now),
          endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
          recurrence: recurrenceNone,
          projectId: p1Id,
        ),
      );

      // Save sync state with lastSync in the past
      final lastSyncTime = now.subtract(const Duration(minutes: 5));
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );
      await db.syncStates.updateLastSync(lastSyncTime);

      Map<String, dynamic>? receivedBody;

      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://testserver.com/api/sync');
        expect(request.headers['content-type'], contains('application/json'));
        receivedBody = jsonDecode(request.body) as Map<String, dynamic>;

        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Synced',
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
      expect(receivedBody!['userId'], 42);
      expect(receivedBody!['token'], 'token-abc');
      expect(receivedBody!['updates'], isA<Map<String, dynamic>>());
      final updates = receivedBody!['updates'] as Map<String, dynamic>;
      expect((updates['projects'] as List).length, 1);
      expect((updates['timeblocks'] as List).length, 1);
      // Days and times are sent as strings, independent of the time zone of the device
      final sentTimeblock = (updates['timeblocks'] as List).first as Map<String, dynamic>;
      expect(sentTimeblock['date'], const DateConverter().toSql(now));
      expect(sentTimeblock['startTime'], matches(RegExp(r'^\d{2}:\d{2}$')));
      expect(sentTimeblock['endRecurrence'], isNull);
      expect(updates['recordings'], isEmpty);

      // Verify that lastSync timestamp is updated in database
      final updatedState = await syncService.getSyncState();
      expect(updatedState?.lastSync, isNotNull);
      expect(updatedState!.lastSync!.isAfter(lastSyncTime), true);
    });

    test('uploads all entries in batches when there are more than maxUploadEntries', () async {
      // Entries of several tables that mostly share the same lastChange
      const projectCount = maxUploadEntries * 2 + 30;
      final projectIds = <int>[];
      for (var i = 0; i < projectCount; i++) {
        projectIds.add(await db.projectDao.insertProject(
          ProjectsCompanion.insert(name: 'Project $i', color: const Color(0xFF112233)),
        ));
      }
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
            projectId: projectIds.first,
          ),
        );
      }

      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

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
      expect((await syncService.getSyncState())!.lastSync, isNotNull);
    });

    test('keeps lastSync if a later batch fails', () async {
      for (var i = 0; i < maxUploadEntries + 10; i++) {
        await db.projectDao.insertProject(
          ProjectsCompanion.insert(name: 'Project $i', color: const Color(0xFF112233)),
        );
      }
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );

      var requestCount = 0;
      final mockClient = MockClient((request) async {
        requestCount++;
        if (requestCount > 1) {
          return http.Response('error', 500);
        }
        return http.Response(jsonEncode({'success': true, 'data': null}), 200);
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      final result = await syncService.sync();

      expect(result.success, false);
      expect(requestCount, 2);
      expect((await syncService.getSyncState())!.lastSync, isNull);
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

    test('sends deletions with deleteDate after lastSync and deletes them on successful sync', () async {
      final now = DateTime.now();
      final lastSyncTime = now.subtract(const Duration(minutes: 5));

      // 1. Create a project and delete it (deleteDate is ~now, so after lastSyncTime)
      final pId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project to Delete', color: const Color(0xFF112233)),
      );
      final p = (await db.projectDao.getProjectById(pId))!;
      await db.projectDao.deleteEntry(pId);

      // 2. Insert an old deletion with deleteDate before lastSyncTime
      await db.into(db.deletions).insert(
        DeletionsCompanion.insert(
          table: 'timeblocks',
          syncIdHash: 'old-sync-id-hash',
          deleteDate: lastSyncTime.subtract(const Duration(minutes: 10)),
        ),
      );

      // Verify 2 deletions in db
      expect((await db.select(db.deletions).get()).length, 2);

      // Configure sync state
      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );
      await db.syncStates.updateLastSync(lastSyncTime);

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
      expect(sentDeletions.length, 1);
      expect(sentDeletions.first['table'], 'projects');
      expect(sentDeletions.first['syncIdHash'], p.syncIdHash);

      // Verify that the sent deletion was removed from the database, but the older deletion was not sent/deleted
      final remainingDeletions = await db.select(db.deletions).get();
      expect(remainingDeletions.length, 1);
      expect(remainingDeletions.first.syncIdHash, 'old-sync-id-hash');
    });

    test('does not delete synced deletions if sync fails', () async {
      final now = DateTime.now();
      final lastSyncTime = now.subtract(const Duration(minutes: 5));

      final pId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Project to Delete', color: const Color(0xFF112233)),
      );
      await db.projectDao.deleteEntry(pId);

      expect((await db.select(db.deletions).get()).length, 1);

      await db.syncStates.saveConnection(
        url: 'http://testserver.com',
        userId: 42,
        userToken: 'test-name',
        token: 'token-abc',
      );
      await db.syncStates.updateLastSync(lastSyncTime);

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
