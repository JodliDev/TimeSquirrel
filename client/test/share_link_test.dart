import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/screens/projects_screen.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:time_squirrel_client/share_link/share.dart';
import 'package:time_squirrel_client/share_link/shared_link_app.dart';
import 'package:time_squirrel_client/share_link/shared_link_service.dart';
import 'package:time_squirrel_client/widgets/share_dialog.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

const _url = 'http://testserver.com';
const _token = 'share-token';

const _projectHashId = 'p1';

/// A task payload as stored by the server (see SyncableDao.toServerJson)
Map<String, dynamic> _serverTask(String syncIdHash, {String? title, int lastChange = 1000}) => {
      'id': 7,
      'lastChange': lastChange,
      'syncIdHash': syncIdHash,
      'userId': 3,
      'isTeam': false,
      'title': title ?? 'Task $syncIdHash',
      'description': '',
      'isDone': false,
      'completeDate': null,
      'projectId': _projectHashId,
      'beginDate': null,
      'dueDate': null,
      'reminderDate': 5000,
      'priority': 0,
      'sortOrder': 10,
      'tags': <String>[],
      'assignedTo': null,
    };

Map<String, dynamic> _loadAnswer({
  bool canCreate = true,
  bool canEdit = true,
  bool canDelete = true,
  List<Map<String, dynamic>>? tasks,
}) =>
    {
      'shareType': 'project',
      'project': jsonEncode({
        'id': 4,
        'lastChange': 1000,
        'syncIdHash': _projectHashId,
        'userId': 3,
        'isTeam': false,
        'name': 'Shared',
        'color': 0xFF2196F3,
        'defaultPaymentType': 'none',
        'defaultPayment': null,
      }),
      'permissions': {'canCreate': canCreate, 'canEdit': canEdit, 'canDelete': canDelete},
      'tasks': [
        for (final task in tasks ?? [_serverTask('t1'), _serverTask('t2')]) {'payload': jsonEncode(task)},
      ],
    };

/// The answer of the server for a link of the task t1 (without its project)
Map<String, dynamic> _taskLoadAnswer({bool canEdit = true}) => {
      'shareType': 'task',
      'permissions': {'canCreate': false, 'canEdit': canEdit, 'canDelete': false},
      'tasks': [
        {'payload': jsonEncode(_serverTask('t1'))},
      ],
    };

Map<String, dynamic> _shareJson(
  int id, {
  String shareType = 'project',
  String entryIdHash = 'p1',
  bool canCreate = false,
  bool canEdit = false,
  bool canDelete = false,
  int? expires,
}) =>
    {
      'shareId': id,
      'shareType': shareType,
      'entryIdHash': entryIdHash,
      'token': 'token$id',
      'canCreate': canCreate,
      'canEdit': canEdit,
      'canDelete': canDelete,
      'createdDate': 1000,
      'expires': expires,
    };

void main() {
  late AppDatabase db;
  late FakeServer server;

  setUp(() {
    db = createTestDatabase();
  });

  SharedLinkService createService() {
    final service = SharedLinkService(db: db, server: server.createServerClient(), baseUrl: _url, token: _token);
    addTearDown(service.dispose);
    return service;
  }

  Future<Task> localTask(String syncIdHash) async => (await db.taskDao.getEntryBySyncIdHash(syncIdHash))!;

  /// Waits until the uploads that were started by changes of the database are done
  Future<void> uploadsDone() async {
    for (var i = 0; i < 20; ++i) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  group('shareTokenFromUri', () {
    test('reads the token of share links', () {
      expect(shareTokenFromUri(Uri.parse('https://example.com/app?share=abc_DEF-123')), 'abc_DEF-123');
      // Flutter adds its route as fragment, the query stays
      expect(shareTokenFromUri(Uri.parse('https://example.com/app?share=abc#/projects')), 'abc');
      expect(shareTokenFromUri(Uri.parse('https://example.com/app/?share=abc')), 'abc');
      expect(shareTokenFromUri(Uri.parse('https://example.com/app#/projects')), isNull);
      expect(shareTokenFromUri(Uri.parse('https://example.com/app')), isNull);
      expect(shareTokenFromUri(Uri.parse('https://example.com/app?share=')), isNull);
      expect(shareTokenFromUri(Uri.parse('https://example.com/app?share=a/b')), isNull);
    });

    test('builds links that can be read again', () {
      final share = Share.fromJson(_shareJson(1));
      final link = share.link('https://example.com/');
      expect(link, 'https://example.com/app?share=token1');
      expect(shareTokenFromUri(Uri.parse(link)), 'token1');
      // The server tells the type when the link is opened
      expect(Share.fromJson(_shareJson(2, shareType: 'task', entryIdHash: 't1')).link('https://example.com'),
          'https://example.com/app?share=token2');
    });
  });

  group('SharedLinkService', () {
    setUp(() {
      server = FakeServer((request) => switch (request.path) {
            '/api/share/load' => _loadAnswer(),
            _ => null,
          });
    });

    test('loads the project and its tasks', () async {
      final shared = await createService().load();
      expect(shared.shareType, ShareType.project);
      expect(shared.project?.name, 'Shared');
      expect(shared.project?.color, const Color(0xFF2196F3));
      expect(shared.projectHashId, _projectHashId);
      expect(shared.permissions.canEdit, isTrue);
      expect(server.lastBodyOf('/api/share/load'), {'token': _token});

      final tasks = await db.taskDao.getAllTasks();
      expect(tasks.map((task) => task.title), ['Task t1', 'Task t2']);
      expect(tasks.every((task) => task.projectHashId == _projectHashId && !task.needsUpload), isTrue);
      expect(tasks.first.reminderDate, DateTime.fromMillisecondsSinceEpoch(5000));
      expect((await db.projectDao.getProjectBySyncIdHash(_projectHashId))?.name, 'Shared');
    });

    test('loads the task of a link of a task, without its project', () async {
      server.handler = (request) => _taskLoadAnswer();
      final shared = await createService().load();
      expect(shared.shareType, ShareType.task);
      expect(shared.project, isNull);
      expect(shared.projectHashId, _projectHashId);
      expect(shared.permissions.canEdit, isTrue);
      expect(shared.permissions.canDelete, isFalse);
      expect((await db.taskDao.getAllTasks()).map((task) => task.syncIdHash), ['t1']);
      expect(await db.projectDao.getProjectBySyncIdHash(_projectHashId), isNull);
    });

    test('refuses links it can not show', () async {
      server.handler = (request) => {..._loadAnswer(), 'shareType': 'timeblock'};
      await expectLater(createService().load(), throwsFormatException);
      server.handler = (request) => {..._taskLoadAnswer(), 'tasks': <Object>[]};
      await expectLater(createService().load(), throwsFormatException);
    });

    test('skips malformed tasks', () async {
      server.handler = (request) => _loadAnswer(tasks: [_serverTask('t1'), {..._serverTask('t2'), 'title': 5}]);
      await createService().load();
      expect((await db.taskDao.getAllTasks()).map((task) => task.syncIdHash), ['t1']);
    });

    test('replaces everything when loading again', () async {
      final service = createService();
      await service.load();
      server.handler = (request) => request.path == '/api/share/load'
          ? _loadAnswer(tasks: [_serverTask('t3')])
          : throw http.ClientException('offline');
      await db.taskDao.updateTask((await localTask('t1')).copyWith(title: 'Not uploaded'));
      await db.taskDao.deleteEntry((await localTask('t2')).id);
      await uploadsDone();

      await service.load();
      expect((await db.taskDao.getAllTasks()).map((task) => task.syncIdHash), ['t3']);
      expect(await db.taskDao.getEntriesToUpload(), isEmpty);
      expect(await db.deletionDao.getAllDeletions(), isEmpty);
    });

    test('uploads the full payload of changed tasks right away', () async {
      final service = createService();
      await service.load();
      await db.taskDao.setTaskDone(await localTask('t1'), true);
      await uploadsDone();

      final body = server.lastBodyOf('/api/share/change')!;
      expect(body['token'], _token);
      expect(body['deletions'], isEmpty);
      final update = (body['updates'] as List).single as Map<String, dynamic>;
      expect(update, {
        ..._serverTask('t1'),
        'id': update['id'],
        'lastChange': update['lastChange'],
        'isDone': true,
        'completeDate': update['completeDate'],
      });
      expect(update['completeDate'], isNotNull);

      final task = await localTask('t1');
      expect(task.needsUpload, isFalse);
      expect(task.isDone, isTrue);
    });

    test('uploads new and deleted tasks', () async {
      final service = createService();
      await service.load();
      await db.taskDao.addTask(title: 'New', projectHashId: _projectHashId);
      await uploadsDone();
      final created = (server.lastBodyOf('/api/share/change')!['updates'] as List).single as Map;
      expect(created['title'], 'New');
      expect(created['projectId'], _projectHashId);

      await db.taskDao.deleteEntry((await localTask('t2')).id);
      await uploadsDone();
      final deletion = (server.lastBodyOf('/api/share/change')!['deletions'] as List).single as Map;
      expect(deletion['syncIdHash'], 't2');
      expect(await db.deletionDao.getAllDeletions(), isEmpty);
      expect(await db.taskDao.getEntriesToUpload(), isEmpty);
    });

    test('uploads many changes in several requests', () async {
      final service = createService();
      await service.load();
      final bodies = <Map<String, dynamic>>[];
      server.handler = (request) {
        bodies.add(request.body);
        return null;
      };
      await db.batch((batch) {
        for (var i = 0; i < 150; ++i) {
          batch.insert(db.tasks, TasksCompanion.insert(title: 'Task $i', projectHashId: _projectHashId, syncIdHash: Value('new$i')));
        }
      });
      await uploadsDone();
      expect(bodies.map((body) => (body['updates'] as List).length), [100, 50]);
      expect(await db.taskDao.getEntriesToUpload(), isEmpty);
    });

    test('reports refused changes without marking them as uploaded', () async {
      final service = createService();
      await service.load();
      server.handler = (request) => const FakeServerError('errorNoEntryPermission');
      final errors = <Object>[];
      service.uploadErrors.listen(errors.add);

      await db.taskDao.updateTask((await localTask('t1')).copyWith(title: 'Renamed'));
      await uploadsDone();
      expect(errors.single, isA<ServerException>().having((e) => e.errorKey, 'errorKey', 'errorNoEntryPermission'));
      expect((await localTask('t1')).needsUpload, isTrue);
    });

    test('keeps changes that could not be uploaded', () async {
      final service = createService();
      await service.load();
      server.handler = (request) => throw http.ClientException('offline');
      final errors = <Object>[];
      service.uploadErrors.listen(errors.add);

      await db.taskDao.updateTask((await localTask('t1')).copyWith(title: 'Offline'));
      await uploadsDone();
      expect(errors, hasLength(1));
      expect((await localTask('t1')).needsUpload, isTrue);

      server.handler = (request) => null;
      await service.upload();
      final task = await localTask('t1');
      expect(task.title, 'Offline');
      expect(task.needsUpload, isFalse);
      expect(((server.lastBodyOf('/api/share/change')!['updates'] as List).single as Map)['title'], 'Offline');
    });

    test('throws if the link does not work', () async {
      server.handler = (request) => const FakeServerError('shareExpired');
      await expectLater(createService().load(), throwsA(isA<ServerException>()));
    });
  });

  group('SharedLinkScreen', () {
    Future<void> pumpShared(WidgetTester tester, Map<String, dynamic> loadAnswer) async {
      server = FakeServer((request) => switch (request.path) {
            '/api/share/load' => loadAnswer,
            _ => null,
          });
      setScreenSize(tester, const Size(1000, 1000));
      await pumpScreen(tester, const SharedLinkScreen(), db: db, overrides: [
        sharedLinkServiceProvider.overrideWith((ref) => createService()),
      ]);
    }

    testScreen('shows the tasks of the link', (tester) async {
      await pumpShared(tester, _loadAnswer());
      expect(find.text('Shared'), findsOneWidget);
      expect(find.text('Task t1'), findsOneWidget);
      expect(find.text('Task t2'), findsOneWidget);
      expect(findNewTaskLine(), findsOneWidget);
    });

    testScreen('hides what a read only link does not allow', (tester) async {
      await pumpShared(tester, _loadAnswer(canCreate: false, canEdit: false, canDelete: false));
      expect(findNewTaskLine(), findsNothing);

      await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
      await tester.pumpAndSettle();
      expect(find.text('This link does not allow changing tasks.'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect((await db.taskDao.getAllTasks()).any((task) => task.isDone), isFalse);

      await openTaskDialog(tester, 'Task t1');
      expect(find.byType(TaskDialog), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.text('Reminder'), findsNothing);
    });

    testScreen('can edit but not delete tasks with an edit link', (tester) async {
      await pumpShared(tester, _loadAnswer(canCreate: false, canEdit: true, canDelete: false));
      await openTaskDialog(tester, 'Task t1');
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      expect(find.byIcon(Icons.delete), findsNothing);

      await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Renamed');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Renamed'), findsOneWidget);
      expect(((server.lastBodyOf('/api/share/change')!['updates'] as List).single as Map)['title'], 'Renamed');
    });

    testScreen('loads everything again when a change is refused', (tester) async {
      await pumpShared(tester, _loadAnswer(canCreate: false, canEdit: true, canDelete: false));
      var loads = 0;
      server.handler = (request) {
        if (request.path == '/api/share/change') return const FakeServerError('errorNoEntryPermission');
        ++loads;
        return _loadAnswer(canCreate: false, canEdit: false, canDelete: false);
      };
      await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
      await tester.pumpAndSettle();

      expect(loads, 1);
      expect((await db.taskDao.getAllTasks()).any((task) => task.isDone || task.needsUpload), isFalse);
    });

    testScreen('shows the details of the task of a link of a task', (tester) async {
      await pumpShared(tester, _taskLoadAnswer());
      expect(find.text('Shared task'), findsOneWidget);
      expect(find.text('Shared'), findsNothing);
      expect(findNewTaskLine(), findsNothing);
      // The fields of the task are shown right away, without a list or a dialog
      expect(find.byType(TaskList), findsNothing);
      expect(find.widgetWithText(TextFormField, 'Task t1'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Save'), findsOneWidget);
      expect(find.byIcon(Icons.delete), findsNothing);
      expect(find.text('Reminder'), findsNothing);
      // Links can not be shared again
      expect(find.byTooltip('Share task'), findsNothing);

      await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Renamed');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Task saved'), findsOneWidget);
      // Still shown after saving
      expect(find.widgetWithText(TextFormField, 'Renamed'), findsOneWidget);
      final update = (server.lastBodyOf('/api/share/change')!['updates'] as List).single as Map;
      expect(update['title'], 'Renamed');
      expect(update['projectId'], _projectHashId);
    });

    testScreen('only shows the task of a read only link of a task', (tester) async {
      await pumpShared(tester, {
        ..._taskLoadAnswer(canEdit: false),
        'tasks': [
          {
            'payload': jsonEncode({
              ..._serverTask('t1'),
              'description': 'Some **details**\n\n- [ ] Item',
              'dueDate': '2026-12-24',
              'tags': ['urgent'],
            }),
          },
        ],
      });
      expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);

      // Only set values are shown, and nothing can be changed
      await tester.tap(find.byIcon(Icons.check_box_outline_blank));
      await tester.pumpAndSettle();
      expect((await localTask('t1')).description, contains('- [ ] Item'));
      final title = tester.widget<TextField>(find.descendant(of: find.widgetWithText(TextFormField, 'Task t1'), matching: find.byType(TextField)));
      expect(title.readOnly, isTrue);
      expect(find.text('Priority'), findsNothing);
      expect(find.text('Begin date'), findsNothing);
      expect(find.textContaining('Dec 24, 2026'), findsOneWidget);
      final dueDate = tester.widget<InputChip>(find.ancestor(of: find.textContaining('Dec 24, 2026'), matching: find.byType(InputChip)));
      expect(dueDate.onPressed, isNull);
      expect(dueDate.onDeleted, isNull);
      expect(find.widgetWithText(Chip, 'urgent'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);

      // The description is only shown rendered
      expect(find.text('Write'), findsNothing);
      expect(find.text('Tap to edit'), findsNothing);
      await tester.tap(find.textContaining('details'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testScreen('shows the loaded task again when reloading', (tester) async {
      await pumpShared(tester, _taskLoadAnswer());
      await tester.enterText(find.widgetWithText(TextFormField, 'Title'), 'Not saved');
      server.handler = (request) => {
            ..._taskLoadAnswer(),
            'tasks': [
              {'payload': jsonEncode(_serverTask('t1', title: 'Changed by the owner', lastChange: 2000))},
            ],
          };
      await tester.tap(find.byTooltip('Reload'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'Changed by the owner'), findsOneWidget);
    });

    testScreen('shows why a link can not be opened', (tester) async {
      await pumpShared(tester, {..._loadAnswer(), 'shareType': 'timeblock'});
      expect(find.text('The link could not be opened. Check your connection.'), findsOneWidget);
    });

    testScreen('shows why a link does not work', (tester) async {
      server = FakeServer((request) => const FakeServerError('shareExpired'));
      await pumpScreen(tester, const SharedLinkScreen(), db: db, overrides: [
        sharedLinkServiceProvider.overrideWith((ref) => createService()),
      ]);
      expect(find.text('This link has expired.'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('ShareDialog for projects', () {
    late String projectHashId;
    late List<Map<String, dynamic>> shares;

    setUp(() async {
      projectHashId = await addTestProject(db, name: 'Work');
      shares = [_shareJson(1)];
      server = FakeServer((request) {
        switch (request.path) {
          case '/api/share/list':
            return {'shares': shares};
          case '/api/share/create':
            final share = _shareJson(shares.length + 1);
            shares.add(share);
            return {'share': share};
          case '/api/share/update':
            final index = shares.indexWhere((share) => share['shareId'] == request.body['shareId']);
            shares[index] = {
              ...shares[index],
              for (final key in ['canCreate', 'canEdit', 'canDelete', 'expires'])
                if (request.body.containsKey(key)) key: request.body[key],
            };
            return {'share': shares[index]};
          case '/api/share/delete':
            shares.removeWhere((share) => share['shareId'] == request.body['shareId']);
            return null;
        }
        return null;
      });
    });

    Future<void> openDialog(WidgetTester tester) async {
      setScreenSize(tester, const Size(1000, 1200));
      await pumpScreen(tester, const ProjectsScreen(), db: db, syncService: createTestSyncService(db, server));
      await tester.tap(find.byIcon(Icons.share_outlined));
      await tester.pumpAndSettle();
    }

    testScreen('is only offered for synced personal projects', (tester) async {
      await pumpScreen(tester, const ProjectsScreen(), db: db, syncService: createTestSyncService(db, server));
      expect(find.byIcon(Icons.share_outlined), findsNothing);

      await db.syncStates.saveConnection(url: _url, userId: 1, token: 'token');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.share_outlined), findsOneWidget);

      final project = (await db.projectDao.getProjectBySyncIdHash(projectHashId))!;
      expect(ShareDialog.canShare(isTeam: true, syncState: await db.syncStates.getSyncState()), isFalse);
      expect(ShareDialog.canShare(isTeam: project.isTeam, syncState: await db.syncStates.getSyncState()), isTrue);
    });

    testScreen('lists, creates, changes and deletes share links', (tester) async {
      await db.syncStates.saveConnection(url: _url, userId: 1, token: 'token');
      await openDialog(tester);

      expect(server.lastBodyOf('/api/share/list'),
          {'userId': 1, 'token': 'token', 'shareType': 'project', 'entryIdHash': projectHashId});
      expect(find.text('$_url/app?share=token1'), findsOneWidget);
      expect(find.text('Never expires'), findsOneWidget);

      await tester.tap(find.text('Create link'));
      await tester.pumpAndSettle();
      expect(server.lastBodyOf('/api/share/create'), {
        'userId': 1,
        'token': 'token',
        'shareType': 'project',
        'entryIdHash': projectHashId,
        'canCreate': false,
        'canEdit': false,
        'canDelete': false,
        'expires': null,
      });
      expect(find.text('$_url/app?share=token2'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilterChip, 'Edit tasks').first);
      await tester.pumpAndSettle();
      expect(server.lastBodyOf('/api/share/update'), {
        'userId': 1,
        'token': 'token',
        'shareId': 1,
        'canCreate': false,
        'canEdit': true,
        'canDelete': false,
      });
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Edit tasks').first).selected, isTrue);

      await tester.tap(find.byTooltip('Delete link').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(server.lastBodyOf('/api/share/delete')!['shareId'], 1);
      expect(find.text('$_url/app?share=token1'), findsNothing);
      expect(find.text('$_url/app?share=token2'), findsOneWidget);
    });

    testScreen('removes the expiry date of a link', (tester) async {
      shares = [_shareJson(1, expires: DateTime(2020, 1, 2).millisecondsSinceEpoch)];
      await db.syncStates.saveConnection(url: _url, userId: 1, token: 'token');
      await openDialog(tester);
      expect(find.textContaining('Expired after'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove expiry date'));
      await tester.pumpAndSettle();
      expect(server.lastBodyOf('/api/share/update'), {'userId': 1, 'token': 'token', 'shareId': 1, 'expires': null});
      expect(find.text('Never expires'), findsOneWidget);
    });
  });

  group('ShareDialog for tasks', () {
    late Task task;
    late List<Map<String, dynamic>> shares;

    setUp(() async {
      final projectHashId = await addTestProject(db, name: 'Work');
      await db.taskDao.addTask(title: 'Write report', projectHashId: projectHashId);
      task = (await db.taskDao.getAllTasks()).single;
      shares = [_shareJson(1, shareType: 'task', entryIdHash: task.syncIdHash, canEdit: true)];
      server = FakeServer((request) {
        switch (request.path) {
          case '/api/share/list':
            return {'shares': shares};
          case '/api/share/create':
            final share = _shareJson(shares.length + 1, shareType: 'task', entryIdHash: task.syncIdHash);
            shares.add(share);
            return {'share': share};
        }
        return null;
      });
    });

    Future<void> pumpTaskDialog(WidgetTester tester, Task task) async {
      setScreenSize(tester, const Size(1000, 1200));
      await pumpScreen(
        tester,
        TaskDialog(projectHashId: task.projectHashId, initialTask: task),
        db: db,
        syncService: createTestSyncService(db, server),
      );
    }

    testScreen('is only offered for existing personal tasks with the sync', (tester) async {
      await pumpTaskDialog(tester, task);
      expect(find.byTooltip('Share task'), findsNothing);

      await db.syncStates.saveConnection(url: _url, userId: 1, token: 'token');
      await tester.pumpAndSettle();
      expect(find.byTooltip('Share task'), findsOneWidget);

      await pumpTaskDialog(tester, task.copyWith(isTeam: true));
      expect(find.byTooltip('Share task'), findsNothing);
    });

    testScreen('lists and creates the links of the task', (tester) async {
      await db.syncStates.saveConnection(url: _url, userId: 1, token: 'token');
      await pumpTaskDialog(tester, task);
      await tester.tap(find.byTooltip('Share task'));
      await tester.pumpAndSettle();

      expect(find.text('Share Write report'), findsOneWidget);
      expect(server.lastBodyOf('/api/share/list'),
          {'userId': 1, 'token': 'token', 'shareType': 'task', 'entryIdHash': task.syncIdHash});
      expect(find.text('$_url/app?share=token1'), findsOneWidget);
      // Tasks can not be added through the link of a task
      expect(find.widgetWithText(FilterChip, 'Add tasks'), findsNothing);
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Edit task')).selected, isTrue);
      // The task of a link can never be deleted through it
      expect(find.widgetWithText(FilterChip, 'Delete task'), findsNothing);
      expect(find.widgetWithText(FilterChip, 'Delete tasks'), findsNothing);

      await tester.tap(find.text('Create link'));
      await tester.pumpAndSettle();
      expect(server.lastBodyOf('/api/share/create'), {
        'userId': 1,
        'token': 'token',
        'shareType': 'task',
        'entryIdHash': task.syncIdHash,
        'canCreate': false,
        'canEdit': false,
        'canDelete': false,
        'expires': null,
      });
      expect(find.text('$_url/app?share=token2'), findsOneWidget);
    });
  });
}
