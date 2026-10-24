import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/l10n/gen_l10n/app_localizations.dart';
import 'package:time_squirrel_client/providers/todos_provider.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';
import 'package:time_squirrel_client/widgets/todo_dropdown_button.dart';

/// Bounded alternative to pumpAndSettle
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late AppDatabase database;
  late int projId;
  late int recordingId;
  late int timeblockId;

  setUp(() async {
    database = AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory()));

    projId = await database.projectDao.addProject(name: 'Work', color: const Color(0xFF2196F3));
    final now = DateTime(2026, 9, 1, 10, 0);
    recordingId = await database.recordingDao.startRecording(projectId: projId, now: now);
    timeblockId = await database.timeblockDao.addTimeblock(
      title: 'Block',
      date: now,
      startTime: now,
      endTime: now.add(const Duration(hours: 1)),
      recurrence: recurrenceDaily,
      color: Colors.blue,
      projectId: projId,
    );
  });

  tearDown(() => database.close());

  group('ToDo database', () {
    test('ToDos can be connected to recordings and timeblocks', () async {
      final recToDo = await database.recordingToDoDao.addToDoForOwner(recordingId, title: 'Rec ToDo', description: 'Details');
      final tbToDo = await database.timeblockToDoDao.addToDoForOwner(timeblockId, title: 'Same title');
      final tbToDo2 = await database.timeblockToDoDao.addToDoForOwner(timeblockId, title: 'Same title');

      final recToDos = await database.recordingToDoDao.watchToDosForOwner(recordingId).first;
      expect(recToDos.map((t) => t.id), [recToDo]);
      expect(recToDos.first.description, 'Details');
      expect(recToDos.first.isDone, isFalse);

      final tbToDos = await database.timeblockToDoDao.watchToDosForOwner(timeblockId).first;
      expect(tbToDos.map((t) => t.id), [tbToDo, tbToDo2]);
      expect(tbToDos[0].syncIdHash, isNot(tbToDos[1].syncIdHash));

      // The same ToDo can be connected to multiple entries
      await database.recordingToDoDao.insertLink(recordingId, tbToDo);
      expect((await database.recordingToDoDao.watchToDosForOwner(recordingId).first).length, 2);
    });

    test('setDone changes isDone', () async {
      final id = await database.recordingToDoDao.addToDoForOwner(recordingId, title: 'ToDo');
      await database.toDoDao.setDone((await database.toDoDao.getToDo(id))!, true);
      expect((await database.toDoDao.getToDo(id))!.isDone, isTrue);
    });

    test('deleting a ToDo deletes its links and records deletions', () async {
      final id = await database.recordingToDoDao.addToDoForOwner(recordingId, title: 'ToDo');
      await database.timeblockToDoDao.insertLink(timeblockId, id);

      await database.toDoDao.deleteEntry(id);

      expect(await database.toDoDao.getAllToDos(), isEmpty);
      expect(await database.select(database.recordingToDos).get(), isEmpty);
      expect(await database.select(database.timeblockToDos).get(), isEmpty);
      final deletedTables = (await database.deletionDao.getAllDeletions()).map((d) => d.table);
      expect(deletedTables, containsAll(['todo', 'recording_todo', 'timeblock_todo']));
    });

    test('deleting a recording or timeblock deletes its links but keeps the ToDos', () async {
      await database.recordingToDoDao.addToDoForOwner(recordingId, title: 'Rec ToDo');
      await database.timeblockToDoDao.addToDoForOwner(timeblockId, title: 'Tb ToDo');

      await database.recordingDao.deleteEntry(recordingId);
      await database.timeblockDao.deleteEntry(timeblockId);

      expect(await database.select(database.recordingToDos).get(), isEmpty);
      expect(await database.select(database.timeblockToDos).get(), isEmpty);
      expect((await database.toDoDao.getAllToDos()).length, 2);
      final deletedTables = (await database.deletionDao.getAllDeletions()).map((d) => d.table);
      expect(deletedTables, containsAll(['recording_todo', 'timeblock_todo']));
    });

    test('links reference syncIdHashes in json and are mapped back to local ids', () async {
      final toDoId = await database.recordingToDoDao.addToDoForOwner(recordingId, title: 'ToDo');
      final link = (await database.select(database.recordingToDos).get()).single;
      final toDo = (await database.toDoDao.getToDo(toDoId))!;
      final recording = (await database.recordingDao.getAllRecordings()).single;

      final json = await database.recordingToDoDao.mapToJson(link);
      expect(json['recordingId'], recording.syncIdHash);
      expect(json['toDoId'], toDo.syncIdHash);

      final restored = await database.recordingToDoDao.getFromJson(json);
      expect(restored.recordingId, recordingId);
      expect(restored.toDoId, toDoId);
    });

    test('timeblocks reference the syncIdHash of their project in json', () async {
      final timeblock = (await database.timeblockDao.getTimeblock(timeblockId))!;
      final project = (await database.projectDao.getProjectById(projId))!;
      final json = await database.timeblockDao.mapToJson(timeblock);
      expect(json['projectId'], project.syncIdHash);
    });

    test('sync applies ToDos before their links, independent of server order', () async {
      await database.syncStateDao.savePrimarySyncState(url: 'http://test', enabled: true, userId: 1, token: 'token');
      final recording = (await database.recordingDao.getAllRecordings()).single;
      final serverTime = DateTime.now().add(const Duration(hours: 1));

      final mockClient = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'OK',
            'data': {
              'updates': {
                'recording_todo': [
                  jsonEncode({
                    'id': 50,
                    'syncIdHash': 'server-link-1',
                    'recordingId': recording.syncIdHash,
                    'toDoId': 'server-todo-1',
                    'lastChange': serverTime.toIso8601String(),
                  }),
                ],
                'todo': [
                  jsonEncode({
                    'id': 40,
                    'syncIdHash': 'server-todo-1',
                    'title': 'Server ToDo',
                    'description': '',
                    'isDone': true,
                    'lastChange': serverTime.toIso8601String(),
                  }),
                ],
              },
            },
          }),
          200,
        );
      });

      final syncService = SyncService(db: database, web: WebService(client: mockClient), autoInit: false);
      final result = await syncService.sync();
      expect(result.success, isTrue, reason: result.message);

      final toDos = await database.recordingToDoDao.watchToDosForOwner(recordingId).first;
      expect(toDos.single.title, 'Server ToDo');
      expect(toDos.single.isDone, isTrue);
    });
  });

  group('ToDoDropdownButton', () {
    Future<void> pumpButton(WidgetTester tester, ToDoOwner owner) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            AppDatabase.provider.overrideWith((ref) => database),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: ToDoDropdownButton(owner: owner, color: Colors.black),
              ),
            ),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('can add, check and delete ToDos', (tester) async {
      final owner = (type: ToDoOwnerType.timeblock, id: timeblockId);
      await pumpButton(tester, owner);
      expect(find.text('No ToDos'), findsOneWidget);

      // Add a ToDo via the "+" button of the menu
      await tester.tap(find.text('No ToDos'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.add));
      await settle(tester);
      await tester.enterText(find.byType(TextFormField).first, 'Write report');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await settle(tester);

      expect(find.text('1 ToDo'), findsOneWidget);
      final toDo = (await database.toDoDao.getAllToDos()).single;
      expect(toDo.title, 'Write report');

      // Check it
      await tester.tap(find.text('1 ToDo'));
      await settle(tester);
      expect(find.text('Write report'), findsOneWidget);
      await tester.tap(find.byType(Checkbox));
      await settle(tester);
      expect((await database.toDoDao.getToDo(toDo.id))!.isDone, isTrue);
      // Menu stays open after checking
      expect(find.text('Write report'), findsOneWidget);

      // Delete it
      await tester.tap(find.byIcon(Icons.delete_outline));
      await settle(tester);
      expect(await database.toDoDao.getAllToDos(), isEmpty);
      expect(find.text('Write report'), findsNothing);
      expect(find.text('No ToDos'), findsOneWidget);

      // Dispose stream queries
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 50));
    });
  });
}
