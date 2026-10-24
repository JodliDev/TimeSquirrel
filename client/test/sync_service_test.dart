import 'dart:convert';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart' hide Table;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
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
          title: const Value('Block 1'),
          date: now,
          startTime: now,
          endTime: now.add(const Duration(hours: 1)),
          recurrence: recurrenceNone,
          color: Colors.white,
          projectId: p1Id,
        ),
      );

      // Save sync state with lastSync in the past
      final lastSyncTime = now.subtract(const Duration(minutes: 5));
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
          lastSync: Value(lastSyncTime),
          userId: const Value(42),
          token: const Value('token-abc'),
        ),
      );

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
      expect((updates['project'] as List).length, 1);
      expect((updates['timeblock'] as List).length, 1);
      expect(updates['recording'], isEmpty);

      // Verify that lastSync timestamp is updated in database
      final updatedState = await syncService.getPrimarySyncState();
      expect(updatedState?.lastSync, isNotNull);
      expect(updatedState!.lastSync!.isAfter(lastSyncTime), true);
    });

    test('creates new entries when syncId does not exist locally', () async {
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
        ),
      );

      final serverTime = DateTime.now();
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'OK',
            'data': {
              'updates': {
                'project': [
                  jsonEncode({
                    'id': 100,
                    'syncIdHash': 'server-proj-1',
                    'name': 'Server Project',
                    'color': 4282550186,
                    'lastChange': serverTime.toIso8601String(),
                  })
                ],
                'timeblock': [
                  jsonEncode({
                    'id': 200,
                    'syncIdHash': 'server-tb-1',
                    'title': 'Server Timeblock',
                    'date': serverTime.toIso8601String(),
                    'startTime': serverTime.toIso8601String(),
                    'endTime': serverTime.add(const Duration(hours: 1)).toIso8601String(),
                    'recurrence': 'none',
                    'color': 4294967295,
                    'projectId': 'server-proj-1',
                    'lastChange': serverTime.toIso8601String(),
                  })
                ],
                'recording': [
                  jsonEncode({
                    'id': 300,
                    'syncIdHash': 'server-rec-1',
                    'projectId': 'server-proj-1',
                    'date': serverTime.toIso8601String(),
                    'startTime': serverTime.toIso8601String(),
                    'endTime': serverTime.add(const Duration(minutes: 30)).toIso8601String(),
                    'lastChange': serverTime.toIso8601String(),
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
      expect(timeblocks.first.title, 'Server Timeblock');

      final recordings = await db.recordingDao.getAllRecordings();
      expect(recordings.length, 1);
      expect(recordings.first.syncIdHash, 'server-rec-1');
      expect(recordings.first.projectId, projects.first.id);
    });

    test('updates local entry if server lastChange is newer, dismisses if local is newer', () async {
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
        ),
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
                'project': [
                  jsonEncode({
                    'id': 1,
                    'syncIdHash': 'sync-p1',
                    'name': 'Updated From Server',
                    'color': 4282550186,
                    'lastChange': newerTime.toIso8601String(),
                  }),
                  jsonEncode({
                    'id': 2,
                    'syncIdHash': 'sync-p2',
                    'name': 'Old Server Should Be Dismissed',
                    'color': 4282550186,
                    'lastChange': newerTime.toIso8601String(),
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
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
        ),
      );

      final serverTime = DateTime.now();
      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'updates': {
                'project': [
                  jsonEncode({
                    'id': 10,
                    'syncIdHash': 'sync-map-1',
                    'name': 'Map Project',
                    'color': 4282550186,
                    'lastChange': serverTime.toIso8601String(),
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
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
        ),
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

    test('login sends credentials to server /login and saves primary syncState with userId and token', () async {
      Map<String, dynamic>? loginBody;
      final mockClient = MockClient((request) async {
        expect(request.url.toString(), 'http://testserver.com/login');
        loginBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'userId': 42,
              'token': 'secret-token-123',
            }
          }),
          200,
        );
      });

      final webService = WebService(client: mockClient);
      final syncService = SyncService(db: db, web: webService, autoInit: false);

      await syncService.login('http://testserver.com/', 'testuser', 'testpass');

      expect(loginBody, isNotNull);
      expect(loginBody!['username'], 'testuser');
      expect(loginBody!['password'], 'testpass');

      final state = await syncService.getPrimarySyncState();
      expect(state, isNotNull);
      expect(state!.url, 'http://testserver.com');
      expect(state.enabled, true);
      expect(state.userId, 42);
      expect(state.token, 'secret-token-123');
    });

    test('sets token and userId to null in database when WebService throws errorNoPermission during sync', () async {
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
          userId: const Value(123),
          token: const Value('valid-token'),
        ),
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
      expect(result.message, contains('errorNoPermission'));

      final state = await syncService.getPrimarySyncState();
      expect(state, isNotNull);
      expect(state!.url, 'http://testserver.com');
      expect(state.enabled, true);
      expect(state.userId, isNull);
      expect(state.token, isNull);
    });

    test('keeps token and userId when WebService throws another error during sync', () async {
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
          userId: const Value(123),
          token: const Value('valid-token'),
        ),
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

      final state = await syncService.getPrimarySyncState();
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
      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
          lastSync: Value(lastSyncTime),
          userId: const Value(42),
          token: const Value('token-abc'),
        ),
      );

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
      expect(sentDeletions.first['table'], 'project');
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

      await db.into(db.syncStates).insert(
        SyncStatesCompanion.insert(
          url: 'http://testserver.com',
          enabled: const Value(true),
          lastSync: Value(lastSyncTime),
          userId: const Value(42),
          token: const Value('token-abc'),
        ),
      );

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

    test('applies server deletions by sync table name and legacy sql table name', () async {
      final p1Id = await db.projectDao.addProject(name: 'Project 1', color: const Color(0xFF112233));
      final p2Id = await db.projectDao.addProject(name: 'Project 2', color: const Color(0xFF445566));
      final p1 = (await db.projectDao.getProjectById(p1Id))!;
      final p2 = (await db.projectDao.getProjectById(p2Id))!;
      await db.syncStateDao.savePrimarySyncState(url: 'http://testserver.com', enabled: true, userId: 1, token: 'token');

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'OK',
            'data': {
              'updates': {},
              'deletions': [
                {'tableName': 'project', 'syncIdHash': p1.syncIdHash},
                {'tableName': 'projects', 'syncIdHash': p2.syncIdHash},
                {'tableName': 'unknown', 'syncIdHash': 'whatever'},
              ],
            },
          }),
          200,
        );
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient), autoInit: false);
      final result = await syncService.sync();
      expect(result.success, true, reason: result.message);
      expect(await db.projectDao.getAllProjects(), isEmpty);
    });

    test('local changes schedule a sync', () async {
      await db.syncStateDao.savePrimarySyncState(url: 'http://testserver.com', enabled: true, userId: 1, token: 'token');
      final mockClient = MockClient((request) async {
        return http.Response(jsonEncode({'success': true, 'message': 'OK', 'data': null}), 200);
      });

      final syncService = SyncService(db: db, web: WebService(client: mockClient));
      // Let the initial sync finish
      await Future.delayed(const Duration(milliseconds: 50));
      syncService.cancelScheduledSync();
      expect(syncService.isScheduled, false);

      await db.toDoDao.addToDo(title: 'New ToDo');
      await Future.delayed(const Duration(milliseconds: 50));
      expect(syncService.isScheduled, true);

      syncService.cancelScheduledSync();
      final toDo = (await db.toDoDao.getAllToDos()).single;
      await db.toDoDao.deleteEntry(toDo.id);
      await Future.delayed(const Duration(milliseconds: 50));
      expect(syncService.isScheduled, true);

      syncService.dispose();
    });
  });
}
