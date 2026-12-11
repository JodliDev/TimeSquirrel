import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:time_squirrel_client/screens/team_screen.dart';
import 'package:time_squirrel_client/screens/team_statistics_tab.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;

  /// Paths of the requests to the server
  late List<String> requests;

  /// The team the server reports during a sync
  int? teamId;

  setUp(() async {
    db = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));
    requests = [];
    teamId = null;
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, userToken: 'name', token: 'token');
    await db.teamStates.saveUserLabel('Bob');
  });

  tearDown(() async {
    await db.close();
  });

  SyncService createSyncService() {
    final client = MockClient((request) async {
      requests.add(request.url.path);
      final data = switch (request.url.path) {
        '/api/sync' => {
            'updates': {},
            'deletions': [],
            'teamId': teamId,
            'permissions': teamId == null ? null : const TeamPermissions(readTasks: true).toJson(),
          },
        '/api/team/getJoinInfo' => {'updates': {}, 'deletions': [], 'teamToken': 'team-token'},
        '/api/team/getInfo' => {
            'teamLabel': 'Squirrels',
            'users': [
              {'userId': 1, 'userLabel': 'Bob'},
              {'userId': 2, 'userLabel': 'Alice'},
            ],
          },
        _ => null,
      };
      return http.Response(jsonEncode({'success': true, 'data': data}), 200);
    });
    return SyncService(db: db, web: WebService(client: client), autoInit: false);
  }

  Future<void> savePendingRequest(DateTime date) =>
      db.teamStates.saveJoinRequest(TeamJoinRequest(joinSecret: 'secret', joinCode: 'ABCDEF', date: date));

  testScreen('a pending request syncs when opened and on refresh until the user was added to the team', (tester) async {
    await savePendingRequest(DateTime.now());
    await pumpScreen(tester, db, createSyncService(), const TeamScreen());

    expect(find.text('ABCDEF'), findsOneWidget);
    expect(requests, ['/api/sync']);

    // An admin approved the request in the meantime
    teamId = 5;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();

    expect(requests, ['/api/sync', '/api/sync', '/api/team/getJoinInfo']);
    final team = await db.teamStates.getTeamState();
    expect(team.teamId, 5);
    expect(team.joinRequest, isNull);
    expect(find.text('ABCDEF'), findsNothing);
  });

  testScreen('cancels a pending request', (tester) async {
    await savePendingRequest(DateTime.now());
    await pumpScreen(tester, db, createSyncService(), const TeamScreen());

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();

    expect(requests, ['/api/sync', '/api/team/cancel']);
    expect((await db.teamStates.getTeamState()).joinRequest, isNull);
  });

  testScreen('removes an expired request without asking the server', (tester) async {
    await savePendingRequest(DateTime.now().subtract(TeamJoinRequest.lifetime + const Duration(minutes: 1)));
    await pumpScreen(tester, db, createSyncService(), const TeamScreen());

    expect(requests, isEmpty);
    expect((await db.teamStates.getTeamState()).joinRequest, isNull);
    expect(find.text('ABCDEF'), findsNothing);
  });

  group('statistics tab', () {
    /// Opens the team statistics of a member with [permissions]. The own recording (not synced yet) is running.
    Future<void> openStatistics(WidgetTester tester, TeamPermissions permissions) async {
      teamId = 5;
      await db.teamStates.saveTeam(teamId: 5, permissions: permissions);
      final projectId = await db.projectDao.insertProject(
        ProjectsCompanion.insert(name: 'Acorns', color: const Color(0xFF4CAF50), isTeam: const Value(true)),
      );
      final projectHashId = (await db.projectDao.getProjectById(projectId))!.syncIdHash;
      final today = DateTime.now();
      await db.recordingDao.insertRecording(RecordingsCompanion.insert(
        projectHashId: projectHashId,
        date: DateTime(today.year, today.month, today.day),
        startTime: const WallTime(hour: 0, minute: 0),
        isTeam: const Value(true),
      ));
      await db.recordingDao.insertRecording(RecordingsCompanion.insert(
        projectHashId: projectHashId,
        date: DateTime(today.year, today.month, today.day),
        startTime: const WallTime(hour: 0, minute: 0),
        endTime: const Value(WallTime(hour: 0, minute: 0, second: 1)),
        isTeam: const Value(true),
        userId: const Value(2),
      ));
      await pumpScreen(tester, db, createSyncService(), const TeamScreen());
      await tester.tap(find.text('Statistics'));
      await tester.pumpAndSettle();
    }

    testScreen('shows the time of all members to users that can see their recordings', (tester) async {
      await openStatistics(tester, const TeamPermissions(readTimeblocks: true, readRecordings: true));

      expect(requests, contains('/api/team/getInfo'));
      // The tabs are scrollable as well
      final list = find.descendant(of: find.byType(TeamStatisticsTab), matching: find.byType(Scrollable)).first;
      await tester.scrollUntilVisible(find.text('Time per member and project'), 300, scrollable: list);
      await tester.pumpAndSettle();
      expect(find.text('Alice'), findsWidgets);
      expect(find.text('Bob (you)'), findsWidgets);
    });

    for (final permissions in const [
      TeamPermissions(readTasks: true),
      TeamPermissions(readRecordings: true),
      TeamPermissions(readTimeblocks: true),
    ]) {
      testScreen('is hidden without permission to see recordings and timeblocks (${permissions.toJson()})', (tester) async {
        teamId = 5;
        await db.teamStates.saveTeam(teamId: 5, permissions: permissions);
        await pumpScreen(tester, db, createSyncService(), const TeamScreen());

        expect(find.text('Team projects'), findsOneWidget);
        expect(find.text('Team settings'), findsOneWidget);
        expect(find.text('Statistics'), findsNothing);
      });
    }

    testScreen('admins can see the statistics', (tester) async {
      teamId = 5;
      await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(isAdmin: true));
      await pumpScreen(tester, db, createSyncService(), const TeamScreen());

      expect(find.text('Statistics'), findsOneWidget);
    });
  });

  testScreen('members can change their name in the team settings', (tester) async {
    teamId = 5;
    await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions());
    await pumpScreen(tester, db, createSyncService(), const TeamScreen());
    await tester.tap(find.text('Team settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Change your name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Bobby ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(requests, containsAllInOrder(['/api/setUserLabel', '/api/team/getInfo']));
    expect((await db.teamStates.getTeamState()).userLabel, 'Bobby');
    expect(find.text('Bobby'), findsOneWidget);
  });

  group('member menu', () {
    /// Opens the team settings of a member with [permissions] and the menu of Alice
    Future<void> openMenu(WidgetTester tester, TeamPermissions permissions) async {
      teamId = 5;
      await db.teamStates.saveTeam(teamId: 5, permissions: permissions);
      await pumpScreen(tester, db, createSyncService(), const TeamScreen());
      await tester.tap(find.text('Team settings'));
      await tester.pumpAndSettle();
      final menu = find.descendant(of: find.widgetWithText(ListTile, 'Alice'), matching: find.byType(PopupMenuButton<String>));
      if (menu.evaluate().isNotEmpty) {
        await tester.tap(menu);
        await tester.pumpAndSettle();
      }
    }

    testScreen('shows the calendar of members to users that can see timeblocks and recordings', (tester) async {
      await openMenu(tester, const TeamPermissions(readTimeblocks: true, readRecordings: true));
      expect(find.text('View calendar'), findsOneWidget);
      expect(find.text('Change permissions'), findsNothing);
    });

    testScreen('has no menu without the permissions to see the calendar', (tester) async {
      await openMenu(tester, const TeamPermissions(readTimeblocks: true, readTasks: true));
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    });

    testScreen('admins can see calendars and change permissions', (tester) async {
      await openMenu(tester, const TeamPermissions(isAdmin: true));
      expect(find.text('View calendar'), findsOneWidget);
      expect(find.text('Change permissions'), findsOneWidget);
    });
  });
}
