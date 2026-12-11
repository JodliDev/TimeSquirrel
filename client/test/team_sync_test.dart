import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart' hide Table;
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:time_squirrel_client/wall_time.dart';

const ownUserId = 42;
const otherUserId = 7;
const admin = TeamPermissions(isAdmin: true);
const write = TeamPermissions(writeTasks: true, writeTimeblocks: true, writeProjects: true);

/// A project as the server sends it (the payload of the client with userId and isTeam)
String projectPayload(String syncIdHash, {bool isTeam = true, int userId = otherUserId, String? name, DateTime? lastChange}) {
  return jsonEncode({
    'id': 1,
    'syncIdHash': syncIdHash,
    'name': name ?? syncIdHash,
    'color': 4282550186,
    'defaultPaymentType': paymentTypeNone,
    'lastChange': (lastChange ?? DateTime(2026, 1, 1)).toIso8601String(),
    'userId': userId,
    'isTeam': isTeam,
  });
}

Map<String, dynamic> syncData({List<String> projects = const [], List<Map<String, dynamic>> deletions = const [], int? teamId, TeamPermissions? permissions}) {
  return {
    'updates': {'projects': projects},
    'deletions': deletions,
    'teamId': teamId,
    'permissions': permissions?.toJson(),
  };
}

http.Response success(Object? data) => http.Response(jsonEncode({'success': true, 'data': data}), 200);

void main() {
  late AppDatabase db;
  late List<http.Request> requests;

  setUp(() async {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: ownUserId, userToken: 'name', token: 'token');
  });

  tearDown(() async {
    await db.close();
  });

  /// Creates a [SyncService] whose server responds with [respond] (by path of the request)
  SyncService createService(http.Response Function(String path, Map<String, dynamic> body) respond) {
    final client = MockClient((request) async {
      requests.add(request);
      return respond(request.url.path, jsonDecode(request.body) as Map<String, dynamic>);
    });
    return SyncService(db: db, web: WebService(client: client), autoInit: false);
  }

  /// Adds a project and returns its syncIdHash
  Future<String> addProject(String name, {bool isTeam = false}) async {
    final id = await db.projectDao.addProject(name: name, color: const Color(0xFF112233), isTeam: isTeam);
    return (await db.projectDao.getProjectById(id))!.syncIdHash;
  }

  group('isTeam of entries', () {
    test('is taken from the project when entries are added or changed', () async {
      final teamProject = await addProject('team', isTeam: true);
      final personalProject = await addProject('personal');
      final now = DateTime(2026, 3, 3, 10);

      await db.recordingDao.startRecording(projectHashId: teamProject, now: now);
      await db.taskDao.addTask(title: 'task', projectHashId: teamProject);
      await db.timeblockDao.addTimeblock(
        description: null,
        date: now,
        startTime: const TimeOfDay(hour: 9, minute: 0),
        endTime: const TimeOfDay(hour: 10, minute: 0),
        recurrence: recurrenceNone,
        projectHashId: teamProject,
      );
      final recording = (await db.recordingDao.getAllRecordings()).single;
      expect(recording.isTeam, true);
      expect((await db.taskDao.getAllTasks()).single.isTeam, true);
      expect((await db.timeblockDao.getAllTimeblocks()).single.isTeam, true);

      // Moved to a personal project
      await db.recordingDao.updateRecording(recording.copyWith(projectHashId: personalProject));
      expect((await db.recordingDao.getAllRecordings()).single.isTeam, false);
      final task = (await db.taskDao.getAllTasks()).single;
      await db.taskDao.updateTask(task.copyWith(projectHashId: personalProject));
      expect((await db.taskDao.getAllTasks()).single.isTeam, false);
    });

    test('open recordings of other members are not split at midnight', () async {
      final project = await addProject('team', isTeam: true);
      final yesterday = DateTime(2026, 3, 2);
      for (final (syncIdHash, userId) in [('own', ownUserId), ('other', otherUserId), ('unsynced', null)]) {
        await db.recordingDao.insertRecording(RecordingsCompanion.insert(
          projectHashId: project,
          date: yesterday,
          startTime: const WallTime(hour: 20, minute: 0),
          syncIdHash: Value(syncIdHash),
          userId: Value(userId),
        ));
      }

      await db.recordingDao.splitOpenRecordingsSpanningMidnight(DateTime(2026, 3, 3, 8));

      final recordings = await db.recordingDao.getAllRecordings();
      final ended = {for (final r in recordings.where((r) => r.date == yesterday)) r.syncIdHash: r.endTime != null};
      expect(ended, {'own': true, 'other': false, 'unsynced': true});
      expect(recordings.where((r) => r.date == DateTime(2026, 3, 3)), hasLength(2));
    });
  });

  group('team changes', () {
    test('loads all entries of a new team via getJoinInfo', () async {
      final service = createService((path, body) => switch (path) {
            '/api/sync' => success(syncData(teamId: 5, permissions: write)),
            '/api/team/getJoinInfo' => success({
                ...syncData(projects: [projectPayload('teamProject')], teamId: 5, permissions: write),
                'teamToken': 'teamToken',
                'teamLabel': 'Team',
              }),
            _ => throw 'Unexpected request $path',
          });

      expect((await service.sync()).success, true);

      final project = (await db.projectDao.getAllProjects()).single;
      expect(project.syncIdHash, 'teamProject');
      expect(project.isTeam, true);
      expect(project.userId, otherUserId);
      final team = await db.teamStates.getTeamState();
      expect(team.teamId, 5);
      expect(team.teamToken, 'teamToken');
      expect(team.permissions, write);
      expect(team.canRead(timeblocksTable), true);

      // getJoinInfo is only needed when the team changes
      requests.clear();
      expect((await service.sync()).success, true);
      expect(requests.map((r) => r.url.path), ['/api/sync']);
    });

    test('deletes the team projects (and their entries) after leaving the team', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: admin);
      await db.teamStates.saveTeamToken('teamToken');
      final teamProject = await addProject('team', isTeam: true);
      await addProject('personal');
      await db.taskDao.addTask(title: 'task', projectHashId: teamProject);
      final service = createService((path, body) => success(syncData()));

      expect((await service.sync()).success, true);

      expect((await db.projectDao.getAllProjects()).map((p) => p.name), ['personal']);
      expect(await db.taskDao.getAllTasks(), isEmpty);
      // Synced to the other devices of the user
      expect((await db.deletionDao.getAllDeletions()).map((d) => d.table), ['projects']);
      final team = await db.teamStates.getTeamState();
      expect(team.teamId, isNull);
      expect(team.teamToken, isNull);
      expect(team.permissions, isNull);
    });

    test('keeps the entries of the new team when switching teams', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
      await addProject('oldTeam', isTeam: true);
      final service = createService((path, body) => switch (path) {
            '/api/sync' => success(syncData(projects: [projectPayload('newTeam')], teamId: 6)),
            '/api/team/getJoinInfo' => success({...syncData(projects: [projectPayload('newTeam')], teamId: 6), 'teamToken': 't'}),
            _ => throw 'Unexpected request $path',
          });

      expect((await service.sync()).success, true);

      expect((await db.projectDao.getAllProjects()).map((p) => p.syncIdHash), ['newTeam']);
      expect((await db.teamStates.getTeamState()).teamId, 6);
      // Otherwise the next sync would delete the project of the new team
      expect((await db.deletionDao.getAllDeletions()).map((d) => d.syncIdHash), isNot(contains('newTeam')));
    });

    test('removes a pending join request once the user is in a team', () async {
      await db.teamStates.saveJoinRequest(TeamJoinRequest(joinSecret: 's', joinCode: 'ABCDEF', date: DateTime(2026)));
      final service = createService((path, body) => switch (path) {
            '/api/sync' => success(syncData(teamId: 5)),
            '/api/team/getJoinInfo' => success({...syncData(teamId: 5), 'teamToken': 't'}),
            _ => throw 'Unexpected request $path',
          });

      await service.sync();

      expect((await db.teamStates.getTeamState()).joinRequest, isNull);
    });
  });

  group('deletions', () {
    test('team deletions are ignored for entries that exist outside the team', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
      final personalHash = await addProject('personal');
      final teamHash = await addProject('team', isTeam: true);
      final service = createService((path, body) => success(syncData(teamId: 5, deletions: [
            {'tableName': 'projects', 'syncIdHash': personalHash, 'teamId': 5},
            {'tableName': 'projects', 'syncIdHash': teamHash, 'teamId': 5},
          ])));

      expect((await service.sync()).success, true);

      expect((await db.projectDao.getAllProjects()).map((p) => p.name), ['personal']);
    });

    test('personal deletions delete the entry', () async {
      final hash = await addProject('personal');
      final service = createService((path, body) => success(syncData(deletions: [
            {'tableName': 'projects', 'syncIdHash': hash, 'teamId': null},
          ])));

      expect((await service.sync()).success, true);

      expect(await db.projectDao.getAllProjects(), isEmpty);
    });
  });

  group('refused changes', () {
    test('restores the entry of the server and syncs again', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
      await db.projectDao.upsertEntry(await db.projectDao.getFromJson(
          {...jsonDecode(projectPayload('changed', lastChange: DateTime(2026, 1, 1))) as Map<String, dynamic>, 'needsUpload': false}));
      await db.projectDao.upsertEntry(await db.projectDao.getFromJson(
          {...jsonDecode(projectPayload('deleted', lastChange: DateTime(2026, 1, 1))) as Map<String, dynamic>, 'needsUpload': false}));
      // Changed while the user still had the permission
      final changed = (await db.projectDao.getProjectBySyncIdHash('changed'))!;
      await db.projectDao.updateProject(changed.copyWith(name: 'local change'));
      await db.projectDao.deleteEntry((await db.projectDao.getProjectBySyncIdHash('deleted'))!.id);

      final storedEntries = {'changed': projectPayload('changed'), 'deleted': projectPayload('deleted')};
      final service = createService((path, body) {
        final sentNames = [for (final p in body['updates']['projects'] as List) (p as Map)['name']];
        final sentDeletions = [for (final d in body['deletions'] as List) (d as Map)['syncIdHash']];
        final refused = sentNames.contains('local change')
            ? 'changed'
            : sentDeletions.contains('deleted')
                ? 'deleted'
                : null;
        if (refused == null) {
          return success(syncData(teamId: 5));
        }
        return http.Response(jsonEncode({
          'success': false,
          'message': 'errorNoEntryPermission',
          'data': {
            'syncIdHash': refused,
            ...syncData(projects: [storedEntries[refused]!]),
          },
        }), 200);
      });

      final result = await service.sync();

      expect(result.success, true, reason: result.message);
      expect(requests, hasLength(3));
      final projects = await db.projectDao.getAllProjects();
      expect(projects.map((p) => p.name), unorderedEquals(['changed', 'deleted']));
      expect(await db.deletionDao.getAllDeletions(), isEmpty);
    });

    test('gives up after too many refused changes', () async {
      final service = createService((path, body) => http.Response(jsonEncode({
            'success': false,
            'message': 'errorNoEntryPermission',
            'data': {'syncIdHash': 'p', ...syncData(projects: [projectPayload('p')])},
          }), 200));

      final result = await service.sync();

      expect(result.success, false);
      expect(requests, hasLength(maxRefusedChangeRetries + 1));
      // Not mistaken for invalid credentials
      expect((await db.syncStates.getSyncState())!.hasCredentials, true);
    });
  });

  group('permission changes', () {
    test('removes entries of others that can not be read anymore and loads the ones that can be read now', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(readTasks: true, readTimeblocks: true));
      await db.projectDao.upsertEntry(await db.projectDao.getFromJson({...jsonDecode(projectPayload('team')) as Map<String, dynamic>, 'needsUpload': false}));
      final project = (await db.projectDao.getProjectBySyncIdHash('team'))!.syncIdHash;
      for (final (syncIdHash, userId) in [('otherTask', otherUserId), ('ownTask', ownUserId), ('unsyncedTask', null)]) {
        await db.taskDao.insertTask(TasksCompanion.insert(
          title: syncIdHash,
          projectHashId: project,
          syncIdHash: Value(syncIdHash),
          userId: Value(userId),
          lastChange: Value(DateTime(2026)),
          // Entries with a userId were received from the server
          needsUpload: Value(userId == null),
        ));
      }
      var permissions = const TeamPermissions(readTimeblocks: true, readRecordings: true);
      final service = createService((path, body) => switch (path) {
            '/api/sync' => success(syncData(teamId: 5, permissions: permissions)),
            '/api/team/getJoinInfo' => success({...syncData(projects: [projectPayload('team')], teamId: 5, permissions: permissions), 'teamToken': 't'}),
            _ => throw 'Unexpected request $path',
          });

      expect((await service.sync()).success, true);

      // Recordings can be read now
      expect(requests.map((r) => r.url.path), ['/api/sync', '/api/team/getJoinInfo']);
      // Tasks can not be read anymore: the own ones are kept, and the others are not deleted for the other devices
      expect((await db.taskDao.getAllTasks()).map((t) => t.syncIdHash), unorderedEquals(['ownTask', 'unsyncedTask']));
      expect(await db.deletionDao.getAllDeletions(), isEmpty);
      expect((await db.teamStates.getTeamState()).permissions, permissions);

      // Only permissions that can be read are compared
      requests.clear();
      permissions = const TeamPermissions(readTimeblocks: true, readRecordings: true, createTasks: true, createRecordings: true);
      expect((await service.sync()).success, true);
      expect(requests.map((r) => r.url.path), ['/api/sync']);
      expect((await db.teamStates.getTeamState()).permissions, permissions);
    });

    test('removes refused team entries that do not exist on the server', () async {
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
      final project = await addProject('team', isTeam: true);
      await db.taskDao.addTask(title: 'task', projectHashId: project);
      final task = (await db.taskDao.getAllTasks()).single;
      var refused = false;
      final service = createService((path, body) {
        if (refused) {
          return success(syncData(teamId: 5, permissions: const TeamPermissions()));
        }
        refused = true;
        return http.Response(jsonEncode({
          'success': false,
          'message': 'errorNoEntryPermission',
          'data': {
            'syncIdHash': task.syncIdHash,
            ...syncData(deletions: [{'tableName': tasksTable, 'syncIdHash': task.syncIdHash, 'teamId': 5}]),
          },
        }), 200);
      });

      expect((await service.sync()).success, true);

      expect(await db.taskDao.getAllTasks(), isEmpty);
      expect(await db.deletionDao.getAllDeletions(), isEmpty);
    });
  });

  group('TeamPermissions', () {
    TeamState team(TeamPermissions? permissions) => TeamState(teamId: 5, permissions: permissions);
    bool canEdit(TeamState team, String table, {bool isTeam = true, int? userId = otherUserId}) =>
        team.canEdit(ownUserId: ownUserId, table: table, isTeam: isTeam, userId: userId);

    test('allow own, unsynced and personal entries', () {
      expect(canEdit(team(null), tasksTable, userId: ownUserId), true);
      expect(canEdit(team(null), recordingsTable, userId: null), true);
      expect(canEdit(team(null), timeblocksTable, isTeam: false), true);
    });

    test('allow entries of others with the write permission of their table, recordings only for admins', () {
      expect(canEdit(team(null), tasksTable), false);
      expect(canEdit(team(const TeamPermissions(writeTasks: true)), tasksTable), true);
      expect(canEdit(team(const TeamPermissions(writeTasks: true)), timeblocksTable), false);
      expect(canEdit(team(const TeamPermissions(writeProjects: true)), projectsTable), true);
      expect(canEdit(team(write), recordingsTable), false);
      expect(canEdit(team(const TeamPermissions(readRecordings: true, createRecordings: true)), recordingsTable), false);
      expect(canEdit(team(admin), recordingsTable), true);
    });

    test('write permissions imply read permissions and admins have all permissions', () {
      const writer = TeamPermissions(writeTimeblocks: true);
      expect(writer.canRead(timeblocksTable), true);
      expect(writer.canRead(tasksTable), false);
      expect(writer.canCreate(timeblocksTable), false);
      expect(const TeamPermissions().canRead(projectsTable), true);
      // Recordings of others can be seen and recordings can be created independently
      expect(const TeamPermissions(createRecordings: true).canCreate(recordingsTable), true);
      expect(const TeamPermissions(createRecordings: true).canRead(recordingsTable), false);
      expect(const TeamPermissions(readRecordings: true).canRead(recordingsTable), true);
      expect(const TeamPermissions(readRecordings: true).canCreate(recordingsTable), false);
      for (final table in [projectsTable, tasksTable, timeblocksTable, recordingsTable]) {
        expect(admin.canRead(table) && admin.canCreate(table) && admin.canWriteOthers(table), true);
      }
      // Without a team, nothing can be created in the team
      expect(const TeamState(permissions: admin).canCreate(tasksTable), false);
    });

    test('can be serialized', () {
      const permissions = TeamPermissions(readTasks: true, createProjects: true, readRecordings: true, createRecordings: true);
      expect(TeamPermissions.fromJson(permissions.toJson()), permissions);
      expect(TeamPermissions.tryFromJson(null), isNull);
    });
  });
}
