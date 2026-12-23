import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/home_widgets/home_widget_service.dart';
import 'package:time_squirrel_client/screens/home_screen.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  group('HomeWidgetRequest.fromUri', () {
    test('reads the project of the url of the widget', () {
      // As built by WidgetActions.addTask in WidgetSnapshot.swift
      final request = HomeWidgetRequest.fromUri(Uri.parse('timesquirrel://add-task?homeWidget=&project=abc'));
      expect((request as AddTaskRequest).projectHashId, 'abc');
    });

    test('reads the time of the url of the widget', () {
      final time = DateTime(2026, 8, 20, 10, 30);
      final request = HomeWidgetRequest.fromUri(
        Uri.parse('timesquirrel://show-time?homeWidget=&time=${time.millisecondsSinceEpoch}'),
      );
      expect((request as ShowTimeRequest).time, time);
      expect(HomeWidgetRequest.fromUri(Uri.parse('timesquirrel://show-time?time=x')), isNull);
    });

    test('ignores other urls', () {
      expect(HomeWidgetRequest.fromUri(null), isNull);
      expect(HomeWidgetRequest.fromUri(Uri.parse('timesquirrel://add-task?homeWidget=')), isNull);
      expect(HomeWidgetRequest.fromUri(Uri.parse('timesquirrel://toggle-task?homeWidget=&project=abc')), isNull);
      expect(HomeWidgetRequest.fromUri(Uri.parse('other://add-task?homeWidget=&project=abc')), isNull);
    });
  });

  group('a request of the widget', () {
    late AppDatabase db;
    late String projectHashId;
    late StreamController<HomeWidgetRequest> requests;

    setUp(() async {
      db = createTestDatabase();
      projectHashId = await addTestProject(db);
      requests = StreamController();
      addTearDown(requests.close);
    });

    Future<void> pump(WidgetTester tester) => pumpApp(
      tester,
      db: db,
      overrides: [homeWidgetRequestProvider.overrideWith((ref) => requests.stream)],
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

    testScreen('shows the day of a timeblock in the day view, also from another screen', (tester) async {
      await pump(tester);
      final context = tester.element(find.byType(HomeScreen));
      GoRouter.of(context).go('/settings');
      await tester.pumpAndSettle();

      for (final time in [DateTime(2026, 9, 10, 9), DateTime(2026, 8, 25, 14), DateTime(2026, 9, 10, 9)]) {
        requests.add(ShowTimeRequest(time));
        await tester.pumpAndSettle();
        expect(find.text(DateFormat.yMMMEd().format(time)), findsOneWidget);
      }

      // Switches from the other views to the day view
      await tester.tap(find.text('Month'));
      await tester.pumpAndSettle();
      requests.add(ShowTimeRequest(DateTime(2026, 8, 25, 14)));
      await tester.pumpAndSettle();
      expect(find.text(DateFormat.yMMMEd().format(DateTime(2026, 8, 25))), findsOneWidget);
    }, at: DateTime(2026, 8, 20, 10, 30));

    testScreen('is ignored if the project was deleted', (tester) async {
      await pump(tester);
      await request(tester, 'deleted');
      expect(find.byType(TaskDialog), findsNothing);
    });
  });
}
