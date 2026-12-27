import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/pro_provider.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/screens/team_screen.dart';
import 'package:time_squirrel_client/screens/team_statistics_tab.dart';
import 'package:time_squirrel_client/wall_time.dart';

import 'helpers/fake_purchase_backend.dart';
import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;

  /// The team the server reports during a sync
  int? teamId;

  setUp(() async {
    db = createTestDatabase();
    teamId = null;
    server = FakeServer((request) => switch (request.path) {
          '/api/sync' => {
              'updates': {},
              'deletions': [],
              'teamId': teamId,
              'permissions': teamId == null ? null : const TeamPermissions(readTasks: true).toJson(),
            },
          '/api/team/getJoinInfo' => {'updates': {}, 'deletions': []},
          '/api/team/getInfo' => {
              'teamLabel': 'Squirrels',
              'users': [
                {'userId': 1, 'userLabel': 'Bob'},
                {'userId': 2, 'userLabel': 'Alice'},
              ],
            },
          _ => null,
        });
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');
    await db.teamStates.saveUserLabel('Bob');
  });

  Future<void> pumpTeamScreen(WidgetTester tester) =>
      pumpScreen(tester, const TeamScreen(), db: db, syncService: createTestSyncService(db, server));

  /// Joins team 5 with [permissions] (the server reports the same team during a sync)
  Future<void> joinTeam(TeamPermissions permissions) {
    teamId = 5;
    return db.teamStates.saveTeam(teamId: 5, permissions: permissions);
  }

  Future<void> savePendingRequest(DateTime date) =>
      db.teamStates.saveJoinRequest(TeamJoinRequest(joinSecret: 'secret', joinCode: 'ABCDEF', date: date));

  testScreen('a pending request syncs when opened and on refresh until the user was added to the team', (tester) async {
    await savePendingRequest(DateTime.now());
    await pumpTeamScreen(tester);

    expect(find.text('ABCDEF'), findsOneWidget);
    expect(server.paths, ['/api/sync']);

    // An admin approved the request in the meantime
    teamId = 5;
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();

    // The team screen loads the info of the new team
    expect(server.paths, ['/api/sync', '/api/sync', '/api/team/getJoinInfo', '/api/team/getInfo']);
    final team = await db.teamStates.getTeamState();
    expect(team.teamId, 5);
    expect(team.joinRequest, isNull);
    expect(find.text('ABCDEF'), findsNothing);
  });

  testScreen('cancels a pending request', (tester) async {
    await savePendingRequest(DateTime.now());
    await pumpTeamScreen(tester);

    await tester.tap(find.text('Cancel request'));
    await tester.pumpAndSettle();

    expect(server.paths, ['/api/sync', '/api/team/cancel']);
    expect((await db.teamStates.getTeamState()).joinRequest, isNull);
  });

  testScreen('removes an expired request without asking the server', (tester) async {
    await savePendingRequest(DateTime.now().subtract(TeamJoinRequest.lifetime + const Duration(minutes: 1)));
    await pumpTeamScreen(tester);

    expect(server.paths, isEmpty);
    expect((await db.teamStates.getTeamState()).joinRequest, isNull);
    expect(find.text('ABCDEF'), findsNothing);
  });

  testScreen('the sync button syncs with the server', (tester) async {
    await joinTeam(const TeamPermissions(readTasks: true));
    await pumpTeamScreen(tester);
    expect(server.paths, ['/api/team/getInfo']);

    await tester.tap(find.byTooltip('Sync Now'));
    await tester.pumpAndSettle();

    expect(server.paths.skip(1).first, '/api/sync');
  });

  testScreen('the sync button is hidden without sync', (tester) async {
    await db.syncStates.setEnabled(false);
    await pumpTeamScreen(tester);

    expect(find.byTooltip('Sync Now'), findsNothing);
  });

  group('statistics tab', () {
    /// Opens the team statistics of a member with [permissions]. The own recording (not synced yet) is running.
    Future<void> openStatistics(WidgetTester tester, TeamPermissions permissions) async {
      await joinTeam(permissions);
      final projectHashId = await addTestProject(db, name: 'Acorns', isTeam: true);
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
      await pumpTeamScreen(tester);
      await tester.tap(find.text('Statistics'));
      await tester.pumpAndSettle();
    }

    testScreen('shows the time of all members to users that can see their recordings', (tester) async {
      await openStatistics(tester, const TeamPermissions(readTimeblocks: true, readRecordings: true));

      expect(server.paths, contains('/api/team/getInfo'));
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
        await joinTeam(permissions);
        await pumpTeamScreen(tester);

        expect(find.text('Team projects'), findsOneWidget);
        expect(find.text('Team settings'), findsOneWidget);
        expect(find.text('Statistics'), findsNothing);
      });
    }

    testScreen('admins can see the statistics', (tester) async {
      await joinTeam(const TeamPermissions(isAdmin: true));
      await pumpTeamScreen(tester);

      expect(find.text('Statistics'), findsOneWidget);
    });
  });

  testScreen('creating a team syncs to set it up', (tester) async {
    await pumpTeamScreen(tester);
    expect(find.widgetWithText(AppBar, 'Team'), findsOneWidget);
    final handler = server.handler!;
    server.handler = (request) {
      if (request.path == '/api/team/createTeam') teamId = 5;
      return handler(request);
    };

    await tester.tap(find.widgetWithText(FilledButton, 'Create team'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Team name'), 'Squirrels');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Create team'));
    await tester.pumpAndSettle();

    expect(server.paths, containsAllInOrder(['/api/user/setUserLabel', '/api/team/createTeam', '/api/sync']));
    expect((await db.teamStates.getTeamState()).teamId, 5);
    // The name of the team is shown as title
    expect(find.widgetWithText(AppBar, 'Squirrels'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Team'), findsNothing);
  });

  testScreen('leaving the team syncs to remove the team projects', (tester) async {
    await joinTeam(const TeamPermissions());
    await pumpTeamScreen(tester);
    final handler = server.handler!;
    server.handler = (request) {
      if (request.path == '/api/team/leaveTeam') teamId = null;
      return handler(request);
    };
    await tester.tap(find.text('Team settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Leave team'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Leave team'));
    await tester.pumpAndSettle();

    expect(server.paths, containsAllInOrder(['/api/team/leaveTeam', '/api/sync']));
    expect((await db.teamStates.getTeamState()).teamId, isNull);
  });

  testScreen('admins of a full team are offered an upgrade instead of adding a member', (tester) async {
    final handler = server.handler;
    server.handler = (request) => request.path == '/api/team/getInfo'
        ? {
            'teamLabel': 'Squirrels',
            'memberLimit': 2,
            'users': [
              {'userId': 1, 'userLabel': 'Bob'},
              {'userId': 2, 'userLabel': 'Alice'},
            ],
          }
        : handler?.call(request);
    await joinTeam(const TeamPermissions(isAdmin: true));
    await pumpTeamScreen(tester);
    await tester.tap(find.text('Team settings'));
    await tester.pumpAndSettle();

    expect(find.text('Members (2 of 2)'), findsOneWidget);
    await tester.tap(find.text('Add team member'));
    await tester.pumpAndSettle();
    expect(find.text('Your team is full'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.paths, isNot(contains('/api/team/search')));
  });

  testScreen('members can change their name in the team settings', (tester) async {
    await joinTeam(const TeamPermissions());
    await pumpTeamScreen(tester);
    await tester.tap(find.text('Team settings'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Change your name'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Bobby ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(server.paths, containsAllInOrder(['/api/user/setUserLabel', '/api/team/getInfo']));
    expect((await db.teamStates.getTeamState()).userLabel, 'Bobby');
    expect(find.text('Bobby'), findsOneWidget);
  });

  group('team info', () {
    /// Opens the team settings, where the team name is shown
    Future<void> openSettings(WidgetTester tester) async {
      await pumpTeamScreen(tester);
      await tester.tap(find.text('Team settings'));
      await tester.pumpAndSettle();
    }

    testScreen('is saved after it was loaded from the server', (tester) async {
      await joinTeam(const TeamPermissions());
      await openSettings(tester);

      final saved = await db.teamStates.getTeamInfo();
      expect(saved?.teamLabel, 'Squirrels');
      expect(saved?.members.map((member) => member.userLabel), ['Bob', 'Alice']);
    });

    testScreen('the saved info is shown while the server can not be reached', (tester) async {
      await joinTeam(const TeamPermissions());
      await db.teamStates.saveTeamInfo(const TeamInfo(
        teamLabel: 'Saved squirrels',
        members: [TeamMember(userId: 1, userLabel: 'Bob'), TeamMember(userId: 3, userLabel: 'Carol')],
      ));
      server.handler = (request) => const FakeServerError('offline');
      await openSettings(tester);

      expect(server.paths, contains('/api/team/getInfo'));
      expect(find.widgetWithText(AppBar, 'Saved squirrels'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Saved squirrels'), findsOneWidget);
      expect(find.text('Carol'), findsOneWidget);
    });

    testScreen('the saved info is replaced by the one of the server', (tester) async {
      await joinTeam(const TeamPermissions());
      await db.teamStates.saveTeamInfo(const TeamInfo(teamLabel: 'Saved squirrels', members: []));
      await openSettings(tester);

      expect(find.widgetWithText(AppBar, 'Squirrels'), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Squirrels'), findsOneWidget);
      expect(find.text('Alice'), findsOneWidget);
      expect((await db.teamStates.getTeamInfo())?.teamLabel, 'Squirrels');
    });

    testScreen('is loaded from the server again whenever the screen is opened', (tester) async {
      await joinTeam(const TeamPermissions());
      await pumpTeamScreen(tester);
      expect(server.paths.where((path) => path == '/api/team/getInfo'), hasLength(1));

      // Another member joined in the meantime
      server.handler = (request) => request.path == '/api/team/getInfo'
          ? {
              'teamLabel': 'Squirrels',
              'users': [
                {'userId': 1, 'userLabel': 'Bob'},
                {'userId': 3, 'userLabel': 'Carol'},
              ],
            }
          : null;
      Navigator.of(tester.element(find.byType(TeamScreen))).push(MaterialPageRoute(builder: (_) => const TeamScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Team settings').last);
      await tester.pumpAndSettle();

      expect(server.paths.where((path) => path == '/api/team/getInfo'), hasLength(2));
      expect(find.text('Carol'), findsOneWidget);
    });

    test('is removed when the team changes', () async {
      await joinTeam(const TeamPermissions());
      await db.teamStates.saveTeamInfo(const TeamInfo(teamLabel: 'Squirrels', members: []));
      await db.teamStates.saveTeam(teamId: null, permissions: null);

      expect(await db.teamStates.getTeamInfo(), isNull);
    });
  });

  group('member menu', () {
    /// Opens the team settings of a member with [permissions] and the menu of Alice
    Future<void> openMenu(WidgetTester tester, TeamPermissions permissions) async {
      await joinTeam(permissions);
      await pumpTeamScreen(tester);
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

  group('team subscription', () {
    /// Shows the settings tab of team 5 with [shop] as store
    Future<void> pumpSettings(WidgetTester tester, FakeShop shop, {bool isAdmin = true}) async {
      await joinTeam(TeamPermissions(isAdmin: isAdmin));
      await pumpScreen(
        tester,
        const TeamScreen(),
        db: db,
        syncService: createTestSyncService(db, server),
        overrides: [purchaseServiceProvider.overrideWith((ref) => shop.create(db.settingsDao))],
      );
      await tester.tap(find.text('Team settings'));
      await tester.pumpAndSettle();
    }

    Future<FakeShop> shopWithTeamSubscription() async {
      final shop = FakeShop();
      final id = await shop.create(db.settingsDao).getOwnAppUserId();
      shop.revenueCat.grant(id, PurchaseOption.teamUnlimited, expiry: DateTime.now().add(const Duration(days: 10)));
      return shop;
    }

    testScreen('can be used by the team', (tester) async {
      final shop = await shopWithTeamSubscription();
      final handler = server.handler!;
      server.handler = (request) => request.path == '/api/team/setPurchaseId' ? {'hasTeamPayment': true} : handler(request);
      await pumpSettings(tester, shop);

      expect(find.text('Let the team use your team subscription'), findsOneWidget);
      await tester.tap(find.text('Team subscription'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use'));
      await tester.pumpAndSettle();

      final id = await shop.create(db.settingsDao).getOwnAppUserId();
      expect(server.lastBodyOf('/api/team/setPurchaseId'), containsPair('purchaseId', id));
      expect(find.text('Your team now uses your team subscription'), findsOneWidget);
    });

    testScreen('is not offered without a team subscription', (tester) async {
      await pumpSettings(tester, FakeShop());
      expect(find.text('Team subscription'), findsNothing);
    });

    testScreen('is not offered to members that are not admins', (tester) async {
      await pumpSettings(tester, await shopWithTeamSubscription(), isAdmin: false);
      expect(find.text('Team subscription'), findsNothing);
    });
  });
}
