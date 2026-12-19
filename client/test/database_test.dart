import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/wall_time.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';

import 'helpers/test_database.dart';

void main() {
  late AppDatabase database;

  Future<String> syncIdHashOf(int projectHashId) async =>
      (await database.projectDao.getProjectById(projectHashId))!.syncIdHash;

  setUp(() {
    database = createTestDatabase();
  });

  test('can insert, get, update, and delete projects', () async {
    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Work',
      color: const Color(0xFF2196F3),
    ));

    var projects = await database.projectDao.getAllProjects();
    expect(projects.length, 1);
    expect(projects.first.id, projId);
    expect(projects.first.name, 'Work');
    expect(projects.first.color, const Color(0xFF2196F3));

    final singleProj = await database.projectDao.getProjectById(projId);
    expect(singleProj?.name, 'Work');
    expect(singleProj?.syncIdHash, isNotEmpty);
    expect(singleProj?.lastChange, isNotNull);

    final initialSyncIdHash = singleProj!.syncIdHash;
    final initialLastChange = singleProj.lastChange;

    // Small delay to ensure timestamp difference on second-level unixepoch
    await Future<void>.delayed(const Duration(seconds: 1));

    await database.projectDao.updateProject(projects.first.copyWith(name: 'Personal'));
    projects = await database.projectDao.getAllProjects();
    expect(projects.first.name, 'Personal');
    expect(projects.first.syncIdHash, initialSyncIdHash);
    expect(projects.first.lastChange.isAfter(initialLastChange) ||
        projects.first.lastChange.isAtSameMomentAs(initialLastChange), true);

    await database.projectDao.deleteEntry(projId);
    projects = await database.projectDao.getAllProjects();
    expect(projects.isEmpty, true);

    final deletions = await database.select(database.deletions).get();
    expect(deletions.length, 1);
    expect(deletions.first.table, 'projects');
    expect(deletions.first.syncIdHash, initialSyncIdHash);
    expect(deletions.first.deleteDate, isNotNull);
  });

  test('can insert timeblock with projectHashId foreign key and verify syncId and lastChange', () async {
    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Development',
      color: const Color(0xFF4CAF50),
    ));
    final projSyncIdHash = await syncIdHashOf(projId);

    final now = DateTime.now();
    final blockId = await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      description: const Value('Coding'),
      date: now,
      startTime: TimeOfDay.fromDateTime(now),
      endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 2))),
      recurrence: recurrenceNone,
      projectHashId: projSyncIdHash,
    ));
    expect(blockId, isPositive);

    final timeblocks = await database.timeblockDao.getAllTimeblocks();
    expect(timeblocks.length, 1);
    expect(timeblocks.first.description, 'Coding');
    expect(timeblocks.first.projectHashId, projSyncIdHash);
    expect(timeblocks.first.syncIdHash, isNotEmpty);
    expect(timeblocks.first.lastChange, isNotNull);

    final initialSyncIdHash = timeblocks.first.syncIdHash;
    await Future<void>.delayed(const Duration(seconds: 1));

    await database.timeblockDao.updateTimeblock(timeblocks.first.copyWith(description: Value('Refactoring')));
    final updatedTimeblocks = await database.timeblockDao.getAllTimeblocks();
    expect(updatedTimeblocks.first.description, 'Refactoring');
    expect(updatedTimeblocks.first.syncIdHash, initialSyncIdHash);
  });

  test('can insert and update recording with syncId and lastChange trigger', () async {
    final projId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Meeting',
      color: const Color(0xFF9C27B0),
    ));

    final recId = await database.recordingDao.startRecording(
      projectHashId: await syncIdHashOf(projId),
    );
    expect(recId, isPositive);

    var recordings = await database.recordingDao.getAllRecordings();
    expect(recordings.length, 1);
    expect(recordings.first.syncIdHash, isNotEmpty);
    expect(recordings.first.lastChange, isNotNull);

    final initialSyncIdHash = recordings.first.syncIdHash;
    final initialLastChange = recordings.first.lastChange;

    await Future<void>.delayed(const Duration(seconds: 1));

    await database.recordingDao.stopRecording(recordings.first);
    recordings = await database.recordingDao.getAllRecordings();
    expect(recordings.first.endTime, isNotNull);
    expect(recordings.first.syncIdHash, initialSyncIdHash);
    expect(recordings.first.lastChange.isAfter(initialLastChange) ||
        recordings.first.lastChange.isAtSameMomentAs(initialLastChange), true);
  });

  test('direct SQL trigger test for BEFORE UPDATE on projects, timeblocks, recordings, tasks', () async {
    // 1. Projects trigger
    final pId = await database.projectDao.insertProject(ProjectsCompanion.insert(
      name: 'Initial Project',
      color: const Color(0xFF112233),
    ));
    final pSyncIdHash = await syncIdHashOf(pId);
    // Manually set last_change to an old timestamp (e.g. 1000)
    await database.customStatement('UPDATE projects SET last_change = 1000 WHERE id = ?', [pId]);
    var pRow = await (database.select(database.projects)..where((tbl) => tbl.id.equals(pId))).getSingle();
    expect(pRow.lastChange.millisecondsSinceEpoch ~/ 1000, 1000);

    // Update name via SQL (trigger BEFORE UPDATE will fire and set last_change)
    await database.customStatement('UPDATE projects SET name = ? WHERE id = ?', ['Trigger Updated Project', pId]);
    pRow = await (database.select(database.projects)..where((tbl) => tbl.id.equals(pId))).getSingle();
    expect(pRow.name, 'Trigger Updated Project');
    expect(pRow.lastChange.millisecondsSinceEpoch ~/ 1000, isNot(1000));

    // 2. Timeblocks trigger
    final now = DateTime.now();
    final tbId = await database.timeblockDao.insertTimeblock(TimeblocksCompanion.insert(
      description: const Value('Initial Timeblock'),
      date: now,
      startTime: TimeOfDay.fromDateTime(now),
      endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
      recurrence: recurrenceNone,
      projectHashId: pSyncIdHash,
    ));
    await database.customStatement('UPDATE timeblocks SET last_change = 1000 WHERE id = ?', [tbId]);
    var tbRow = await (database.select(database.timeblocks)..where((tbl) => tbl.id.equals(tbId))).getSingle();
    expect(tbRow.lastChange.millisecondsSinceEpoch ~/ 1000, 1000);

    await database.customStatement('UPDATE timeblocks SET description = ? WHERE id = ?', ['Trigger Updated Timeblock', tbId]);
    tbRow = await (database.select(database.timeblocks)..where((tbl) => tbl.id.equals(tbId))).getSingle();
    expect(tbRow.description, 'Trigger Updated Timeblock');
    expect(tbRow.lastChange.millisecondsSinceEpoch ~/ 1000, isNot(1000));

    // 3. Recordings trigger
    final rId = await database.recordingDao.insertRecording(RecordingsCompanion.insert(
      projectHashId: pSyncIdHash,
      date: now,
      startTime: WallTime.fromDateTime(now),
    ));
    await database.customStatement('UPDATE recordings SET last_change = 1000 WHERE id = ?', [rId]);
    var rRow = await (database.select(database.recordings)..where((tbl) => tbl.id.equals(rId))).getSingle();
    expect(rRow.lastChange.millisecondsSinceEpoch ~/ 1000, 1000);

    await database.customStatement('UPDATE recordings SET end_time = start_time WHERE id = ?', [rId]);
    rRow = await (database.select(database.recordings)..where((tbl) => tbl.id.equals(rId))).getSingle();
    expect(rRow.endTime, rRow.startTime);
    expect(rRow.lastChange.millisecondsSinceEpoch ~/ 1000, isNot(1000));

    // 4. Tasks trigger
    final taskId = await database.taskDao.addTask(title: 'Initial Task', projectHashId: pSyncIdHash);
    await database.customStatement('UPDATE tasks SET last_change = 1000 WHERE id = ?', [taskId]);
    var taskRow = await (database.select(database.tasks)..where((tbl) => tbl.id.equals(taskId))).getSingle();
    expect(taskRow.lastChange.millisecondsSinceEpoch ~/ 1000, 1000);

    await database.customStatement('UPDATE tasks SET is_done = 1 WHERE id = ?', [taskId]);
    taskRow = await (database.select(database.tasks)..where((tbl) => tbl.id.equals(taskId))).getSingle();
    expect(taskRow.isDone, isTrue);
    expect(taskRow.lastChange.millisecondsSinceEpoch ~/ 1000, isNot(1000));
  });

  test('TaskDao CRUD, sync json mapping and deletion', () async {
    final pId = await database.projectDao.addProject(name: 'Task Project', color: const Color(0xFF00FF00));
    final otherPId = await database.projectDao.addProject(name: 'Other Project', color: const Color(0xFFFF0000));
    final project = (await database.projectDao.getProjectById(pId))!;

    final taskId = await database.taskDao.addTask(title: 'Write tests', description: 'For tasks', projectHashId: project.syncIdHash);
    await database.taskDao.addTask(title: 'Other task', projectHashId: await syncIdHashOf(otherPId));

    var tasks = await database.taskDao.watchTasksForProject(project.syncIdHash).first;
    expect(tasks.length, 1);
    expect(tasks.first.title, 'Write tests');
    expect(tasks.first.description, 'For tasks');
    expect(tasks.first.isDone, isFalse);
    expect(tasks.first.syncIdHash, isNotEmpty);

    await database.taskDao.setTaskDone(tasks.first, true);
    tasks = await database.taskDao.watchTasksForProject(project.syncIdHash).first;
    expect(tasks.first.isDone, isTrue);

    // projectHashId is the project syncIdHash, both locally and for syncing
    final json = await database.taskDao.mapToJson(tasks.first);
    expect(json['projectId'], project.syncIdHash);
    final fromJson = await database.taskDao.getFromJson(json);
    expect(fromJson.projectHashId, project.syncIdHash);

    expect(await database.taskDao.deleteEntry(taskId), 1);
    expect(await database.taskDao.watchTasksForProject(project.syncIdHash).first, isEmpty);
    final deletions = await database.deletionDao.getAllDeletions();
    expect(deletions.single.table, 'tasks');
    expect(deletions.single.syncIdHash, tasks.first.syncIdHash);
  });

  test('TaskDao sets the complete date when a task is marked as done and syncs it', () async {
    final pId = await syncIdHashOf(await database.projectDao.addProject(name: 'Task Project', color: const Color(0xFF00FF00)));
    await database.taskDao.addTask(title: 'Task', projectHashId: pId);
    Future<Task> getTask() async => (await database.taskDao.getAllTasks()).single;
    expect((await getTask()).completeDate, isNull);

    final doneAt = DateTime(2026, 11, 3, 14, 30);
    await withClock(Clock.fixed(doneAt), () async => database.taskDao.setTaskDone(await getTask(), true));
    expect((await getTask()).completeDate, doneAt);

    // Marking it as done again keeps the date
    await withClock(Clock.fixed(DateTime(2026, 11, 4)), () async => database.taskDao.setTaskDone(await getTask(), true));
    expect((await getTask()).completeDate, doneAt);

    // Synced as milliseconds since epoch, like lastChange
    final json = await database.taskDao.mapToJson(await getTask());
    expect(json['completeDate'], doneAt.millisecondsSinceEpoch);
    expect((await database.taskDao.getFromJson(json)).completeDate, doneAt);

    await database.taskDao.setTaskDone(await getTask(), false);
    expect((await getTask()).completeDate, isNull);
  });

  test('TaskDao only includes tasks that have begun when filtering by day', () async {
    final pId = await syncIdHashOf(await database.projectDao.addProject(name: 'Task Project', color: const Color(0xFF00FF00)));
    await database.taskDao.addTask(title: 'No begin', projectHashId: pId);
    await database.taskDao.addTask(title: 'Begins Dec 5', beginDate: DateTime(2026, 12, 5), projectHashId: pId);
    await database.taskDao.addTask(title: 'Begins Dec 6', beginDate: DateTime(2026, 12, 6), projectHashId: pId);

    Future<Set<String>> titles({DateTime? visibleOn}) async =>
        (await database.taskDao.watchTasksForProject(pId, visibleOn: visibleOn).first).map((task) => task.title).toSet();

    expect(await titles(), {'No begin', 'Begins Dec 5', 'Begins Dec 6'});
    expect(await titles(visibleOn: DateTime(2026, 12, 4)), {'No begin'});
    expect(await titles(visibleOn: DateTime(2026, 12, 5)), {'No begin', 'Begins Dec 5'});
    expect(await titles(visibleOn: DateTime(2026, 12, 6)), {'No begin', 'Begins Dec 5', 'Begins Dec 6'});

    // A removed begin date is stored
    final dec6 = (await database.taskDao.watchTasksForProject(pId).first).firstWhere((task) => task.title == 'Begins Dec 6');
    await database.taskDao.updateTask(dec6.copyWith(beginDate: const Value(null)));
    expect(await titles(visibleOn: DateTime(2026, 12, 4)), {'No begin', 'Begins Dec 6'});

    // The begin date is synced as YYYY-MM-DD
    final task = (await database.taskDao.watchTasksForProject(pId).first).firstWhere((task) => task.title == 'Begins Dec 5');
    final json = await database.taskDao.mapToJson(task);
    expect(json['beginDate'], '2026-12-05');
    expect((await database.taskDao.getFromJson(json)).beginDate, DateTime(2026, 12, 5));
  });

  test('SettingsDao saves, loads and deletes typed values', () async {
    final dao = database.settingsDao;
    expect(await dao.loadString(SettingsKey.syncUrl), isNull);

    await dao.saveString(SettingsKey.syncUrl, 'https://example.com');
    expect(await dao.loadString(SettingsKey.syncUrl), 'https://example.com');
    await dao.saveString(SettingsKey.syncUrl, 'https://other.com');
    expect(await dao.loadString(SettingsKey.syncUrl), 'https://other.com');

    await dao.saveInt(SettingsKey.syncUserId, 42);
    expect(await dao.loadInt(SettingsKey.syncUserId), 42);
    expect(await dao.loadInt(SettingsKey.syncLastSync), isNull);

    await dao.saveBool(SettingsKey.syncEnabled, true);
    expect(await dao.loadBool(SettingsKey.syncEnabled), true);

    await dao.deleteKey(SettingsKey.syncUrl);
    expect(await dao.loadString(SettingsKey.syncUrl), isNull);
    expect(await dao.loadInt(SettingsKey.syncUserId), 42);
  });

  test('SettingsDao encrypts values, which cannot be changed or moved to another key', () async {
    final dao = database.settingsDao;
    await dao.saveEncryptedString(SettingsKey.purchaseInfo, '{"pro":true}');
    expect(await dao.loadEncryptedString(SettingsKey.purchaseInfo), '{"pro":true}');
    final stored = (await dao.loadString(SettingsKey.purchaseInfo))!;
    expect(stored, isNot(contains('pro')));

    await dao.saveEncryptedInt(SettingsKey.existsSince, 1234);
    expect(await dao.loadEncryptedInt(SettingsKey.existsSince), 1234);

    // Changed outside of the app
    final changed = base64.decode(stored)..last ^= 1;
    await dao.saveString(SettingsKey.purchaseInfo, base64.encode(changed));
    expect(await dao.loadEncryptedString(SettingsKey.purchaseInfo), isNull);
    await dao.saveString(SettingsKey.purchaseInfo, 'not encrypted');
    expect(await dao.loadEncryptedString(SettingsKey.purchaseInfo), isNull);

    // Copied to another key
    await dao.saveString(SettingsKey.existsSince, stored);
    expect(await dao.loadEncryptedString(SettingsKey.existsSince), isNull);

    await dao.saveEncryptedString(SettingsKey.purchaseInfo, null);
    expect(await dao.loadString(SettingsKey.purchaseInfo), isNull);
  });

  test('SyncStates replaces everything of the previous account when saving a new connection', () async {
    expect(await database.syncStates.getSyncState(), isNull);

    await database.syncStates.saveConnection(cloudSync: true, userId: 1, token: 'a');
    final syncTime = DateTime(2025, 5, 1, 12, 0);
    final demoExpiresDate = DateTime(2025, 5, 10, 12, 0);
    await database.syncStates.updateLastSync(syncTime);
    await database.syncStates.saveEmail('test@example.com');
    await database.syncStates.saveCloudPaymentState(CloudPaymentState(demoExpiresDate: demoExpiresDate));
    var state = await database.syncStates.getSyncState();
    expect(state?.enabled, true);
    expect(state?.lastSync, syncTime);
    expect(state?.email, 'test@example.com');
    expect(state?.payment?.isDemo, true);
    expect(state?.payment?.demoExpiresDate, demoExpiresDate);
    expect(state?.payment?.paymentExpired, false);

    await database.syncStates.saveConnection(url: ' https://newserver.com ', userId: 2, token: 'b');
    state = await database.syncStates.getSyncState();
    expect(state?.url, 'https://newserver.com');
    expect(state?.userId, 2);
    expect(state?.enabled, true);
    expect(state?.lastSync, isNull);
    expect(state?.email, isNull);
    expect(state?.payment, isNull);
    expect((await database.syncStates.getCloudPaymentState()).isDemo, false);
  });

  test('SyncStates enables and disables sync without changing the connection', () async {
    await database.syncStates.saveConnection(cloudSync: true, userId: 1, token: 'a');
    await database.syncStates.saveCloudPaymentState(CloudPaymentState(demoExpiresDate: DateTime(2025, 5, 10)));
    final syncTime = DateTime(2025, 5, 1, 12, 0);
    await database.syncStates.updateLastSync(syncTime);

    await database.syncStates.setEnabled(false);
    var state = await database.syncStates.getSyncState();
    expect(state?.enabled, false);
    expect(state?.userId, 1);
    expect(state?.lastSync, syncTime);
    expect(state?.payment?.isDemo, true);

    await database.syncStates.setEnabled(true);
    expect((await database.syncStates.getSyncState())?.enabled, true);
  });

  test('SyncStates clears the payment state together with the credentials', () async {
    await database.syncStates.saveConnection(cloudSync: true, userId: 1, token: 'a');
    await database.syncStates.saveCloudPaymentState(CloudPaymentState(demoExpiresDate: DateTime(2025, 5, 10)));
    await database.syncStates.setCloudPaymentExpired(true);
    expect((await database.syncStates.getSyncState())?.payment?.paymentExpired, true);

    await database.syncStates.clearCredentials();
    final state = await database.syncStates.getSyncState();
    expect(state?.hasCredentials, false);
    expect(state?.payment?.isDemo, false);
    expect(state?.payment?.paymentExpired, false);
  });

  test('SyncStates stores cloud sync without url', () async {
    await database.syncStates.saveConnection(url: 'https://example.com', userId: 1, token: 'a');
    await database.syncStates.saveConnection(cloudSync: true, userId: 2, token: 'b');

    final state = await database.syncStates.getSyncState();
    expect(state?.cloudSync, true);
    expect(state?.url, cloudUrl);
    expect(state?.userId, 2);
    expect(await database.settingsDao.loadString(SettingsKey.syncUrl), isNull);

    await database.syncStates.saveConnection(url: 'https://example.com');
    expect((await database.syncStates.getSyncState())?.cloudSync, false);
  });

  test('DAO sync filtering and upserting methods', () async {
    final t1 = DateTime(2025, 1, 1, 10, 0);
    final t2 = DateTime(2025, 1, 1, 12, 0);

    // 1. Projects
    final pId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Project Sync Test', color: const Color(0xFF00FF00)),
    );
    final p = (await database.projectDao.getProjectById(pId))!;
    expect(await database.projectDao.getEntryBySyncIdHash(p.syncIdHash), isNotNull);

    final changedProjects = await database.projectDao.getAllProjects();
    expect(changedProjects.length, 1);

    // Upsert project with newer timestamp
    final serverProj = Project(
      id: 999,
      name: 'Server Project Updated',
      color: const Color(0xFF00FF00),
      defaultPaymentType: paymentTypeNone,
      lastChange: p.lastChange.add(const Duration(minutes: 5)),
      syncIdHash: p.syncIdHash,
      isTeam: false,
      needsUpload: false,
    );
    await database.projectDao.upsertEntry(serverProj);
    final updatedP = (await database.projectDao.getEntryBySyncIdHash(p.syncIdHash))!;
    expect(updatedP.name, 'Server Project Updated');

    // 2. Timeblocks
    await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('TB Sync Test'),
        date: t1,
        startTime: TimeOfDay.fromDateTime(t1),
        endTime: TimeOfDay.fromDateTime(t2),
        recurrence: recurrenceNone,
        projectHashId: p.syncIdHash,
      ),
    );
    final tb = (await database.timeblockDao.getAllTimeblocks()).first;
    expect(await database.timeblockDao.getEntryBySyncIdHash(tb.syncIdHash), isNotNull);

    final serverTb = Timeblock(
      id: 888,
      description: 'TB Updated From Server',
      date: t1,
      startTime: TimeOfDay.fromDateTime(t1),
      endTime: TimeOfDay.fromDateTime(t2),
      recurrence: recurrenceNone,
      projectHashId: p.syncIdHash,
      lastChange: tb.lastChange.add(const Duration(minutes: 5)),
      syncIdHash: tb.syncIdHash,
      isTeam: false,
      exceptionDates: const [],
      hasFloatingNotification: false,
      needsUpload: false,
    );
    await database.timeblockDao.upsertEntry(serverTb);
    final updatedTb = (await database.timeblockDao.getEntryBySyncIdHash(tb.syncIdHash))!;
    expect(updatedTb.description, 'TB Updated From Server');

    // 3. Recordings
    await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectHashId: p.syncIdHash,
        date: t1,
        startTime: WallTime.fromDateTime(t1),
      ),
    );
    final r = (await database.recordingDao.getAllRecordings()).first;
    expect(await database.recordingDao.getEntryBySyncIdHash(r.syncIdHash), isNotNull);

    final serverRec = Recording(
      id: 777,
      projectHashId: p.syncIdHash,
      date: t1,
      startTime: WallTime.fromDateTime(t1),
      endTime: WallTime.fromDateTime(t2),
      paymentType: paymentTypeNone,
      breaks: const [],
      lastChange: r.lastChange.add(const Duration(minutes: 5)),
      syncIdHash: r.syncIdHash,
      isTeam: false,
      needsUpload: false,
    );
    await database.recordingDao.upsertEntry(serverRec);
    final updatedRec = (await database.recordingDao.getEntryBySyncIdHash(r.syncIdHash))!;
    expect(updatedRec.endTime, WallTime.fromDateTime(t2));
  });

  test('deleteEntry deletes entry and records Deletion entry with table, syncIdHash and deleteDate', () async {
    final now = DateTime.now();

    // 1. Create project, timeblock, and recording
    final pId = await database.projectDao.insertProject(
      ProjectsCompanion.insert(name: 'Project to Delete', color: const Color(0xFF123456)),
    );
    final p = (await database.projectDao.getProjectById(pId))!;

    final tbId = await database.timeblockDao.insertTimeblock(
      TimeblocksCompanion.insert(
        description: const Value('Timeblock to Delete'),
        date: now,
        startTime: TimeOfDay.fromDateTime(now),
        endTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))),
        recurrence: recurrenceNone,
        projectHashId: p.syncIdHash,
      ),
    );
    final tb = (await database.timeblockDao.getAllTimeblocks()).first;

    final recId = await database.recordingDao.insertRecording(
      RecordingsCompanion.insert(
        projectHashId: p.syncIdHash,
        date: now,
        startTime: WallTime.fromDateTime(now),
      ),
    );
    final rec = (await database.recordingDao.getAllRecordings()).first;

    // Verify initial state
    expect(await database.select(database.deletions).get(), isEmpty);

    // Delete recording
    final recDeleteCount = await database.recordingDao.deleteEntry(recId);
    expect(recDeleteCount, 1);
    expect(await database.recordingDao.getAllRecordings(), isEmpty);

    // Delete timeblock
    final tbDeleteCount = await database.timeblockDao.deleteEntry(tbId);
    expect(tbDeleteCount, 1);
    expect(await database.timeblockDao.getAllTimeblocks(), isEmpty);

    // Delete project
    final pDeleteCount = await database.projectDao.deleteEntry(pId);
    expect(pDeleteCount, 1);
    expect(await database.projectDao.getAllProjects(), isEmpty);

    // Verify Deletions table contains all 3 deletion records
    final deletions = await database.deletionDao.getAllDeletions();
    expect(deletions.length, 3);

    expect(deletions[0].table, 'recordings');
    expect(deletions[0].syncIdHash, rec.syncIdHash);
    expect(deletions[0].deleteDate.isBefore(DateTime.now().add(const Duration(seconds: 1))), isTrue);

    expect(deletions[1].table, 'timeblocks');
    expect(deletions[1].syncIdHash, tb.syncIdHash);
    expect(deletions[1].deleteDate.isBefore(DateTime.now().add(const Duration(seconds: 1))), isTrue);

    expect(deletions[2].table, 'projects');
    expect(deletions[2].syncIdHash, p.syncIdHash);
    expect(deletions[2].deleteDate.isBefore(DateTime.now().add(const Duration(seconds: 1))), isTrue);
  });

  test('deletionDao performs query, insert, and delete operations correctly', () async {
    final t1 = DateTime(2026, 1, 1, 10, 0);
    final t2 = DateTime(2026, 1, 1, 12, 0);

    expect(await database.deletionDao.getAllDeletions(), isEmpty);

    await database.deletionDao.insertDeletion(
      table: 'projects',
      syncIdHash: 'hash-proj-1',
      deleteDate: t1,
    );
    final id2 = await database.deletionDao.insertDeletion(
      table: 'timeblocks',
      syncIdHash: 'hash-tb-1',
      deleteDate: t2,
    );

    final all = await database.deletionDao.getAllDeletions();
    expect(all.length, 2);

    final deletedCount = await database.deletionDao.deleteDeletionsByIds([id2]);
    expect(deletedCount, 1);
    expect((await database.deletionDao.getAllDeletions()).length, 1);

    await database.deletionDao.deleteAllDeletions();
    expect(await database.deletionDao.getAllDeletions(), isEmpty);
  });
}
