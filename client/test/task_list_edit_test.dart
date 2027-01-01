import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/providers/share_permissions_provider.dart';
import 'package:time_squirrel_client/share_link/share.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

class _SharePermissions extends SharePermissionsNotifier {
  final SharePermissions permissions;

  _SharePermissions(this.permissions);

  @override
  SharePermissions? build() => permissions;
}

void main() {
  final now = DateTime(2026, 12, 13, 15);
  late AppDatabase db;
  late String projectHashId;

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<List<Task>> tasks() => db.taskDao.getAllTasks();
  Future<List<String>> titles() async => [for (final task in await tasks()) task.title];
  Future<Task> taskTitled(String title) async => (await tasks()).singleWhere((task) => task.title == title);

  /// Adds a task for each of [titles], in this order
  Future<void> addTasks(List<String> titles, {List<String> tags = const []}) async {
    for (final title in titles) {
      final task = await db.taskDao.addTaskAtEnd(title: title, projectHashId: projectHashId);
      if (tags.isNotEmpty) await db.taskDao.updateTask(task.copyWith(tags: tags));
    }
  }

  Future<void> pumpList(WidgetTester tester, {SharePermissions? share, TaskVisibility visibility = TaskVisibility.all}) async {
    setScreenSize(tester, const Size(600, 1000));
    await pumpScreen(
      tester,
      Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId, initialVisibility: visibility))),
      db: db,
      overrides: [if (share != null) sharePermissionsProvider.overrideWith(() => _SharePermissions(share))],
    );
  }

  EditableText? focused(WidgetTester tester) =>
      tester.widgetList<EditableText>(find.byType(EditableText)).where((text) => text.focusNode.hasFocus).firstOrNull;
  String? focusedText(WidgetTester tester) => focused(tester)?.controller.text.replaceAll('\u200B', '');

  Future<void> focusTitle(WidgetTester tester, String title) async {
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
  }

  Future<void> unfocus(WidgetTester tester) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
  }

  Future<void> pressEnter(WidgetTester tester) async {
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
  }

  double topOf(WidgetTester tester, String text) => tester.getTopLeft(find.text(text).first).dy;

  testScreen('Changes the title when the text field loses the focus, without opening the dialog', (tester) async {
    await addTasks(['A']);
    await pumpList(tester);
    await focusTitle(tester, 'A');
    expect(find.byType(TaskDialog), findsNothing);
    await tester.enterText(find.text('A'), 'Renamed ');
    await unfocus(tester);
    expect(await titles(), ['Renamed']);
    expect((await tasks()).single.needsUpload, isTrue);

    await openTaskDialog(tester, 'Renamed ');
    expect(find.byType(TaskDialog), findsOneWidget);
  });

  testScreen('Keeps an unsaved title when the task is checked, and saves it when the list is closed', (tester) async {
    await addTasks(['A']);
    await pumpList(tester);
    await tester.enterText(find.text('A'), 'B');
    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    expect((await taskTitled('B')).isDone, isTrue);

    await tester.enterText(find.text('B'), 'C');
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(await titles(), ['C']);
  });

  testScreen('Shows a title that was changed somewhere else, but keeps the one that is edited', (tester) async {
    await addTasks(['A', 'B']);
    await pumpList(tester);
    await tester.enterText(find.text('A'), 'Edited');
    await db.taskDao.updateTitle((await taskTitled('A')).id, 'Remote A');
    await db.taskDao.updateTitle((await taskTitled('B')).id, 'Remote B');
    await tester.pumpAndSettle();
    expect(find.text('Edited'), findsOneWidget);
    expect(find.text('Remote B'), findsOneWidget);
    await unfocus(tester);
    expect(await titles(), ['Edited', 'Remote B']);
  });

  testScreen('Enter adds an empty task below the current one and focuses it', (tester) async {
    await addTasks(['A', 'B']);
    await pumpList(tester);
    await focusTitle(tester, 'A');
    await tester.enterText(find.text('A'), 'A2');
    await pressEnter(tester);
    expect(await titles(), ['A2', '', 'B']);
    expect(focusedText(tester), '');

    tester.testTextInput.enterText('New');
    await pressEnter(tester);
    expect(await titles(), ['A2', 'New', '', 'B']);
    expect(focusedText(tester), '');
  });

  testScreen('Enter in a tag group adds the task to the group', (tester) async {
    await addTasks(['A', 'B'], tags: ['Home']);
    await pumpList(tester);
    await focusTitle(tester, 'A');
    await pressEnter(tester);
    expect((await taskTitled('')).tags, ['Home']);
    expect(await titles(), ['A', '', 'B']);
    expect(focusedText(tester), '');
  });

  testScreen('The empty line adds a task with the first character and keeps the focus', (tester) async {
    await addTasks(['A']);
    // Moved behind the current time
    await db.taskDao.updateTask((await taskTitled('A')).copyWith(sortOrder: 2000000000));
    await pumpList(tester);
    await tester.tap(findNewTaskLine());
    await tester.pump();
    tester.testTextInput.enterText('N');
    await tester.pumpAndSettle();
    expect(await titles(), ['A', 'N']);
    expect(focusedText(tester), 'N');
    expect(findNewTaskLine(), findsOneWidget);
    expect(tester.getTopLeft(findNewTaskLine()).dy, greaterThan(topOf(tester, 'N')));

    tester.testTextInput.enterText('New');
    // Enter continues in the empty line below
    await pressEnter(tester);
    expect(await titles(), ['A', 'New']);
    expect(focusedText(tester), '');
    tester.testTextInput.enterText('Next');
    await tester.pumpAndSettle();
    await unfocus(tester);
    expect(await titles(), ['A', 'New', 'Next']);
    expect(find.text('Next'), findsOneWidget);
    expect(findNewTaskLine(), findsOneWidget);
  });

  testScreen('Every group has an empty line above its done tasks that adds tasks to the group', (tester) async {
    await addTasks(['Open', 'Done']);
    await addTasks(['Home open', 'Home done'], tags: ['Home']);
    await db.taskDao.setTaskDone(await taskTitled('Done'), true);
    await db.taskDao.setTaskDone(await taskTitled('Home done'), true);
    await pumpList(tester);
    expect(findNewTaskLine(), findsNWidgets(2));
    double lineTop(int index) => tester.getTopLeft(findNewTaskLine().at(index)).dy;
    expect(lineTop(0), greaterThan(topOf(tester, 'Open')));
    expect(lineTop(0), lessThan(topOf(tester, 'Done')));
    expect(lineTop(1), greaterThan(topOf(tester, 'Home open')));
    expect(lineTop(1), lessThan(topOf(tester, 'Home done')));

    await tester.tap(findNewTaskLine().last);
    await tester.pump();
    tester.testTextInput.enterText('New');
    await tester.pumpAndSettle();
    expect((await taskTitled('New')).tags, ['Home']);
    expect(focusedText(tester), 'New');
    expect(find.text('1 / 3'), findsOneWidget);
    final top = topOf(tester, 'New');

    // Collapsing the group while the task is edited keeps the task
    tester.testTextInput.enterText('New task');
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('New task'), findsNothing);
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.text('New task'), findsOneWidget);
    expect((await taskTitled('New task')).tags, ['Home']);
    // It stays where it was entered
    expect(topOf(tester, 'New task'), top);
    expect(findNewTaskLine(), findsNWidgets(2));
  });

  testScreen('Text that is entered while the task is added is not lost', (tester) async {
    await pumpList(tester);
    await tester.tap(findNewTaskLine());
    await tester.pump();
    tester.testTextInput.enterText('N');
    tester.testTextInput.enterText('Ne');
    tester.testTextInput.enterText('New');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(await titles(), ['New']);
    expect(find.text('New'), findsOneWidget);
  });

  testScreen('Backspace of the on-screen keyboard deletes a task with an empty title', at: now, (tester) async {
    await addTasks(['A', 'B', 'C']);
    await pumpList(tester);
    await focusTitle(tester, 'B');
    // Holding Backspace only clears the title
    tester.testTextInput.enterText('');
    tester.testTextInput.enterText('');
    await tester.pumpAndSettle();
    expect(await tasks(), hasLength(3));

    await tester.pump(const Duration(seconds: 1));
    tester.testTextInput.enterText('');
    await tester.pumpAndSettle();
    expect(await titles(), ['A', 'C']);
    expect(focusedText(tester), 'A');

    // The invisible character is not part of the title
    await pressEnter(tester);
    tester.testTextInput.updateEditingValue(const TextEditingValue(text: '\u200Bx', selection: TextSelection.collapsed(offset: 2)));
    await tester.pump();
    expect(focused(tester)!.controller.value, const TextEditingValue(text: 'x', selection: TextSelection.collapsed(offset: 1)));
    await unfocus(tester);
    expect(await titles(), ['A', 'x', 'C']);
  });

  testScreen('Backspace of a physical keyboard deletes a task with an empty title', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      await addTasks(['Long title', 'B']);
      await pumpList(tester);
      await focusTitle(tester, 'B');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(await tasks(), hasLength(2));
      tester.testTextInput.enterText('');
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(await tasks(), hasLength(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
      expect(await titles(), ['Long title']);
      expect(focusedText(tester), 'Long title');
      // The cursor is at the end, instead of selecting the title
      expect(focused(tester)!.controller.selection, const TextSelection.collapsed(offset: 10));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.macOS]) {
    testScreen('Backspace in an empty line focuses the task above (${platform.name})', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await addTasks(['First', 'Last', 'Done']);
        await addTasks(['Tagged'], tags: ['Home']);
        await db.taskDao.setTaskDone(await taskTitled('Done'), true);
        await pumpList(tester);
        for (final (index, title) in ['Last', 'Tagged'].indexed) {
          await tester.tap(findNewTaskLine().at(index));
          await tester.pump();
          if (platform == TargetPlatform.android) {
            tester.testTextInput.enterText('');
          } else {
            await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
          }
          await tester.pumpAndSettle();
          expect(focusedText(tester), title);
          expect(focused(tester)!.controller.selection, TextSelection.collapsed(offset: title.length));
        }
        expect(await tasks(), hasLength(4));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testScreen('Asks before a task with a description is deleted with Backspace', (tester) async {
    await db.taskDao.addTask(title: '', description: 'Notes', projectHashId: projectHashId);
    await pumpList(tester);
    Future<void> pressBackspace() async {
      await tester.tap(find.byType(TextField).first);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pumpAndSettle();
    }

    await pressBackspace();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await tasks(), hasLength(1));
    await pressBackspace();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await tasks(), isEmpty);
  });

  testScreen('Toggles which done tasks are shown', at: now, (tester) async {
    await addTasks(['Open', 'Today', 'Earlier']);
    await db.taskDao.setTaskDone(await taskTitled('Today'), true);
    await db.taskDao.updateTask((await taskTitled('Earlier')).copyWith(isDone: true, completeDate: Value(DateTime(2026, 12, 12, 23))));
    await pumpList(tester, visibility: TaskVisibility.doneOfDay);
    void expectShown(List<String> titles) {
      for (final title in ['Open', 'Today', 'Earlier']) {
        expect(find.text(title), titles.contains(title) ? findsOneWidget : findsNothing, reason: title);
      }
    }

    expectShown(['Open', 'Today']);
    await tester.tap(find.byTooltip('Only done tasks of the day are shown'));
    await tester.pumpAndSettle();
    expectShown(['Open']);
    await tester.tap(find.byTooltip('Done tasks are hidden'));
    await tester.pumpAndSettle();
    expectShown(['Open', 'Today', 'Earlier']);
    await tester.tap(find.byTooltip('All tasks are shown'));
    await tester.pumpAndSettle();
    expectShown(['Open', 'Today']);
  });

  testScreen('Removes all done tasks after a confirmation', (tester) async {
    await addTasks(['Open', 'Done 1', 'Done 2']);
    await db.taskDao.setTaskDone(await taskTitled('Done 1'), true);
    await db.taskDao.setTaskDone(await taskTitled('Done 2'), true);
    await pumpList(tester, visibility: TaskVisibility.hideDone);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove all done tasks'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 done tasks'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await tasks(), hasLength(3));

    await tester.tap(find.widgetWithText(FilledButton, 'Remove all done tasks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await titles(), ['Open']);
    expect(await db.deletionDao.getAllDeletions(), hasLength(2));
  });

  testScreen('A link that can only add tasks adds them with the complete title', (tester) async {
    await addTasks(['A']);
    await pumpList(tester, share: const SharePermissions(canCreate: true));
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'A')).readOnly, isTrue);
    expect(find.widgetWithText(FilledButton, 'Remove all done tasks'), findsNothing);
    await tester.tap(findNewTaskLine());
    await tester.pump();
    tester.testTextInput.enterText('New');
    await tester.pumpAndSettle();
    expect(await titles(), ['A']);
    await pressEnter(tester);
    expect(await titles(), ['A', 'New']);
    expect(focusedText(tester), '');
  });
}
