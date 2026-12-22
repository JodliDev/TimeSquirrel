import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/home_widgets/home_widget_service.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  group('AddTaskRequest.fromUri', () {
    test('reads the project of the url of the widget', () {
      // As built by WidgetActions.addTask in WidgetSnapshot.swift
      final request = AddTaskRequest.fromUri(Uri.parse('timesquirrel://add-task?homeWidget=&project=abc'));
      expect(request?.projectHashId, 'abc');
    });

    test('ignores other urls', () {
      expect(AddTaskRequest.fromUri(null), isNull);
      expect(AddTaskRequest.fromUri(Uri.parse('timesquirrel://add-task?homeWidget=')), isNull);
      expect(AddTaskRequest.fromUri(Uri.parse('timesquirrel://toggle-task?homeWidget=&project=abc')), isNull);
      expect(AddTaskRequest.fromUri(Uri.parse('other://add-task?homeWidget=&project=abc')), isNull);
    });
  });

  group('a request of the widget', () {
    late AppDatabase db;
    late String projectHashId;
    late StreamController<AddTaskRequest> requests;

    setUp(() async {
      db = createTestDatabase();
      projectHashId = await addTestProject(db);
      requests = StreamController();
      addTearDown(requests.close);
    });

    Future<void> pump(WidgetTester tester) => pumpApp(
      tester,
      db: db,
      overrides: [homeWidgetAddTaskProvider.overrideWith((ref) => requests.stream)],
    );

    Future<void> request(WidgetTester tester, String projectHashId) async {
      requests.add(AddTaskRequest(projectHashId));
      await tester.pumpAndSettle();
    }

    testScreen('opens the dialog to add a task, every time but only once at a time', (tester) async {
      await pump(tester);
      expect(find.byType(TaskDialog), findsNothing);

      await request(tester, projectHashId);
      await request(tester, projectHashId);
      expect(tester.widget<TaskDialog>(find.byType(TaskDialog)).projectHashId, projectHashId);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(TaskDialog), findsNothing);

      await request(tester, projectHashId);
      expect(find.byType(TaskDialog), findsOneWidget);
    });

    testScreen('is ignored if the project was deleted', (tester) async {
      await pump(tester);
      await request(tester, 'deleted');
      expect(find.byType(TaskDialog), findsNothing);
    });
  });
}
