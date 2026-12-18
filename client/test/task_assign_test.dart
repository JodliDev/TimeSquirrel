import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/member_avatar.dart';
import 'package:time_squirrel_client/widgets/task_assign_dialog.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late FakeServer server;
  late String teamProjectHashId;
  late String ownProjectHashId;

  setUp(() async {
    db = createTestDatabase();
    server = FakeServer((request) => switch (request.path) {
          '/api/team/getInfo' => {
              'teamLabel': 'Squirrels',
              'users': [
                {'userId': 1, 'userLabel': 'Bob'},
                {'userId': 2, 'userLabel': 'Alice'},
                {'userId': 3, 'userLabel': 'Carol'},
              ],
            },
          _ => null,
        });
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: 1, token: 'token');
    await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(readTasks: true));
    teamProjectHashId = await addTestProject(db, name: 'Team', isTeam: true);
    ownProjectHashId = await addTestProject(db, name: 'Own');
  });

  Future<void> pumpList(WidgetTester tester, String projectHashId) async {
    setScreenSize(tester, const Size(600, 1000));
    await pumpScreen(
      tester,
      Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))),
      db: db,
      syncService: createTestSyncService(db, server),
    );
  }

  Future<Task> addTask(String projectHashId, {int? userId, int? assignedTo}) async {
    await db.taskDao.addTask(title: 'Collect nuts', projectHashId: projectHashId);
    final task = (await db.taskDao.getAllTasks()).single;
    await (db.update(db.tasks)..where((tbl) => tbl.id.equals(task.id)))
        .write(TasksCompanion(userId: Value(userId), assignedTo: Value(assignedTo)));
    return (await db.taskDao.getAllTasks()).single;
  }

  Future<Task> savedTask() async => (await db.taskDao.getAllTasks()).single;

  Future<void> openAssignDialog(WidgetTester tester) async {
    await tester.tap(find.byTooltip('Assign'));
    await tester.pumpAndSettle();
  }

  testScreen('only team tasks can be assigned', (tester) async {
    await addTask(ownProjectHashId);
    await pumpList(tester, ownProjectHashId);

    expect(find.text('Collect nuts'), findsOneWidget);
    expect(find.byTooltip('Assign'), findsNothing);
  });

  testScreen('assigns a team task to a member, "Assign to myself" is the first option', (tester) async {
    await addTask(teamProjectHashId);
    await pumpList(tester, teamProjectHashId);
    expect(find.byType(MemberAvatar), findsNothing);

    await openAssignDialog(tester);
    final options = find.descendant(of: find.byType(TaskAssignDialog), matching: find.byType(ListTile));
    expect(
      [for (final option in tester.widgetList<ListTile>(options)) ((option.title as Text).data)],
      ['Assign to myself', 'Alice', 'Carol'],
    );

    await tester.tap(find.text('Alice'));
    await tester.pumpAndSettle();

    final task = await savedTask();
    expect(task.assignedTo, 2);
    expect(task.needsUpload, isTrue);
    expect((await db.taskDao.mapToJson(task))['assignedTo'], 2);
    // The avatar shows the name on hover
    expect(find.byType(MemberAvatar), findsOneWidget);
    expect(find.byTooltip('Alice'), findsOneWidget);
  });

  testScreen('assigns a task to the user', (tester) async {
    await addTask(teamProjectHashId);
    await pumpList(tester, teamProjectHashId);

    await openAssignDialog(tester);
    expect(find.text('Remove assignment'), findsNothing);
    await tester.tap(find.text('Assign to myself'));
    await tester.pumpAndSettle();

    expect((await savedTask()).assignedTo, 1);
    expect(find.byTooltip('Bob'), findsOneWidget);
  });

  testScreen('removes the assignment', (tester) async {
    await addTask(teamProjectHashId, assignedTo: 3);
    await pumpList(tester, teamProjectHashId);
    expect(find.byTooltip('Carol'), findsOneWidget);

    await openAssignDialog(tester);
    await tester.tap(find.text('Remove assignment'));
    await tester.pumpAndSettle();

    expect((await savedTask()).assignedTo, isNull);
    expect(find.byType(MemberAvatar), findsNothing);
  });

  testScreen('tasks assigned to former members show them as such', (tester) async {
    await addTask(teamProjectHashId, assignedTo: 9);
    await pumpList(tester, teamProjectHashId);

    expect(find.byTooltip('Former member'), findsOneWidget);
  });

  testScreen('tasks of other members can only be assigned with the permission to change them', (tester) async {
    await addTask(teamProjectHashId, userId: 2);
    await pumpList(tester, teamProjectHashId);
    expect(find.text('Collect nuts'), findsOneWidget);
    expect(find.byTooltip('Assign'), findsNothing);

    await db.teamStates.savePermissions(const TeamPermissions(writeTasks: true));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Assign'), findsOneWidget);
  });

  testScreen('the list can hide tasks that are assigned to other members', (tester) async {
    for (final (title, assignedTo) in [('Unassigned', null), ('Mine', 1), ('Alices', 2)]) {
      await db.taskDao.addTask(title: title, projectHashId: teamProjectHashId);
      final task = (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);
      await db.taskDao.assignTask(task, assignedTo);
    }
    Future<void> pump(bool hideAssignedToOthers) => pumpScreen(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: TaskList(projectHashId: teamProjectHashId, hideAssignedToOthers: hideAssignedToOthers),
            ),
          ),
          db: db,
          syncService: createTestSyncService(db, server),
        );

    await pump(true);
    expect(find.text('Unassigned'), findsOneWidget);
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Alices'), findsNothing);

    await pump(false);
    expect(find.text('Alices'), findsOneWidget);
  });

  test('the assignment is removed when a task is moved out of the team', () async {
    final task = await addTask(teamProjectHashId, assignedTo: 2);
    await db.taskDao.updateTask(task.copyWith(projectHashId: ownProjectHashId));

    expect((await savedTask()).assignedTo, isNull);
  });

  test('tasks without an assignment in the payload are not assigned', () async {
    final json = await db.taskDao.mapToJson(await addTask(teamProjectHashId));
    json.remove('assignedTo');

    expect((await db.taskDao.getFromJson(json)).assignedTo, isNull);
  });
}
