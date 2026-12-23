import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/widgets/assigned_tasks_dialog.dart';

import 'helpers/fake_server.dart';
import 'helpers/screen_test_helpers.dart';

const ownUserId = 42;
const otherUserId = 7;

void main() {
  late AppDatabase db;
  late FakeServer server;
  late String projectHashId;

  /// Tasks the server sends with the next sync
  late List<String> serverTasks;

  setUp(() async {
    db = createTestDatabase();
    serverTasks = [];
    server = FakeServer((request) => request.path == '/api/sync'
        ? {
            'updates': {'tasks': serverTasks},
            'deletions': [],
            'teamId': 5,
            'permissions': const TeamPermissions(readTasks: true).toJson(),
          }
        : null);
    await db.syncStates.saveConnection(url: 'http://testserver.com', userId: ownUserId, token: 'token');
    await db.teamStates.saveTeam(teamId: 5, permissions: const TeamPermissions(readTasks: true));
    projectHashId = await addTestProject(db, name: 'Acorns', isTeam: true);
  });

  /// A team task as the server sends it
  String taskPayload(String syncIdHash, {int? assignedTo, bool isDone = false, String? title, DateTime? lastChange}) {
    return jsonEncode({
      'id': 1,
      'syncIdHash': syncIdHash,
      'title': title ?? syncIdHash,
      'description': '',
      'isDone': isDone,
      'projectId': projectHashId,
      'priority': 0,
      'sortOrder': 0,
      'tags': <String>[],
      'lastChange': (lastChange ?? DateTime(2026, 1, 1)).toIso8601String(),
      'userId': otherUserId,
      'isTeam': true,
      'assignedTo': assignedTo,
    });
  }

  /// Syncs with a new [SyncService] and returns the tasks it emitted on [SyncService.assignedTasksStream]
  Future<List<List<Task>>> sync() async {
    final service = createTestSyncService(db, server);
    addTearDown(service.dispose);
    final emitted = <List<Task>>[];
    final subscription = service.assignedTasksStream.listen(emitted.add);
    addTearDown(subscription.cancel);
    expect((await service.sync()).success, isTrue);
    await pumpEventQueue();
    return emitted;
  }

  test('emits the open tasks that were assigned to the user', () async {
    serverTasks = [
      taskPayload('mine', assignedTo: ownUserId),
      taskPayload('done', assignedTo: ownUserId, isDone: true),
      taskPayload('other', assignedTo: otherUserId),
      taskPayload('unassigned'),
    ];

    final emitted = await sync();

    expect(emitted, hasLength(1));
    expect(emitted.single.map((task) => task.syncIdHash), ['mine']);
  });

  test('tasks that were already assigned to the user are not emitted again', () async {
    serverTasks = [taskPayload('mine', assignedTo: ownUserId)];
    await sync();

    // E.g. the title was changed
    serverTasks = [taskPayload('mine', assignedTo: ownUserId, title: 'Renamed', lastChange: DateTime(2026, 1, 2))];
    expect(await sync(), isEmpty);
    expect((await db.taskDao.getEntryBySyncIdHash('mine'))?.title, 'Renamed');
  });

  test('emits tasks that were reassigned to the user', () async {
    serverTasks = [taskPayload('task', assignedTo: otherUserId)];
    expect(await sync(), isEmpty);

    serverTasks = [taskPayload('task', assignedTo: ownUserId, lastChange: DateTime(2026, 1, 2))];
    expect((await sync()).single.map((task) => task.syncIdHash), ['task']);
  });

  test('nothing is emitted if the local task is newer than the one of the server', () async {
    serverTasks = [taskPayload('task')];
    await sync();
    final local = (await db.taskDao.getEntryBySyncIdHash('task'))!;
    await db.taskDao.updateTask(local.copyWith(lastChange: DateTime(2026, 2, 1)), true);

    serverTasks = [taskPayload('task', assignedTo: ownUserId, lastChange: DateTime(2026, 1, 2))];
    expect(await sync(), isEmpty);
  });

  test('tasks that were received while nobody listened are emitted once after the next sync', () async {
    serverTasks = [taskPayload('mine', assignedTo: ownUserId)];
    final backgroundService = createTestSyncService(db, server);
    addTearDown(backgroundService.dispose);
    expect((await backgroundService.sync()).success, isTrue);

    serverTasks = [];
    expect((await sync()).single.map((task) => task.syncIdHash), ['mine']);
    expect(await sync(), isEmpty);
  });

  testScreen('the dialog lists the tasks grouped by project', (tester) async {
    final otherProjectHashId = await addTestProject(db, name: 'Berries', isTeam: true);
    await db.taskDao.addTask(title: 'Collect acorns', projectHashId: projectHashId);
    await db.taskDao.addTask(title: 'Pick berries', projectHashId: otherProjectHashId);
    await db.taskDao.addTask(title: 'Bury acorns', projectHashId: projectHashId);
    final tasks = await db.taskDao.getAllTasks();

    await pumpScreen(tester, Scaffold(body: AssignedTasksDialog(tasks: tasks)), db: db);

    expect(find.text('Tasks assigned to you'), findsOneWidget);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Acorns'), lessThan(top('Collect acorns')));
    expect(top('Collect acorns'), lessThan(top('Bury acorns')));
    expect(top('Bury acorns'), lessThan(top('Berries')));
    expect(top('Berries'), lessThan(top('Pick berries')));
  });
}
