import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/theme.dart';
import 'package:time_squirrel_client/widgets/markdown_text.dart';
import 'package:time_squirrel_client/widgets/task_dialog.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

void main() {
  late AppDatabase db;
  late String projectHashId;

  final longDescription = [for (var i = 1; i <= 80; i++) 'Line $i of the documentation'].join('\n');

  setUp(() async {
    db = createTestDatabase();
    projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
  });

  Future<Task> taskTitled(String title) async => (await db.taskDao.getAllTasks()).singleWhere((task) => task.title == title);

  Future<void> pumpList(WidgetTester tester, Size size, {ThemeData? theme}) async {
    setScreenSize(tester, size);
    await pumpScreen(tester, Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))), db: db, premium: true, theme: theme);
  }

  double dialogHeight(WidgetTester tester) =>
      tester.getSize(find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first).height;

  Finder description() => find.widgetWithText(TextFormField, 'Description');

  group('Phones', () {
    const phone = Size(400, 800);

    testScreen('Adds a task in a full screen dialog', (tester) async {
      await pumpList(tester, phone);
      await openNewTaskDialog(tester);

      expect(find.byType(AppBar), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Add Task'), findsOneWidget);
      expect(find.text('Cancel'), findsNothing);
      expect(find.byIcon(Icons.delete), findsNothing);
      // The description fills the screen below the other fields
      final emptySpace = tester.getBottomLeft(description()) + const Offset(10, 100);
      expect(emptySpace.dy, lessThan(phone.height));

      await tester.enterText(find.byType(TextFormField).first, 'New task');
      await tester.tapAt(emptySpace);
      await tester.pump();
      expect(tester.widget<EditableText>(find.descendant(of: description(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
      await tester.enterText(description(), 'Some notes');
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();

      final task = await taskTitled('New task');
      expect(task.description, 'Some notes');
      expect(find.byType(TaskDialog), findsNothing);
    });

    testScreen('Adds a task only once with a double click', (tester) async {
      await pumpList(tester, phone);
      await openNewTaskDialog(tester);
      await tester.enterText(find.byType(TextFormField).first, 'New task');
      // Pressed again before the first press is saved
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
        ..onPressed!()
        ..onPressed!();
      await tester.pumpAndSettle();

      expect((await db.taskDao.getAllTasks()).map((task) => task.title), ['New task']);
      expect(find.byType(TaskDialog), findsNothing);
    });

    testScreen('Scrolls a long description and closes without saving', (tester) async {
      await db.taskDao.addTask(title: 'Documented', description: longDescription, projectHashId: projectHashId);
      await pumpList(tester, phone);
      await openTaskDialog(tester, 'Documented');
      expect(find.widgetWithText(AppBar, 'Edit Task'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'Changed');
      await tester.dragUntilVisible(find.textContaining('Line 80 of'), find.byType(CustomScrollView), const Offset(0, -300));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(TaskDialog), findsNothing);
      expect((await taskTitled('Documented')).description, longDescription);
    });

    testScreen('Deletes a task from the app bar', (tester) async {
      await db.taskDao.addTask(title: 'Task', projectHashId: projectHashId);
      await pumpList(tester, phone);
      await openTaskDialog(tester, 'Task');

      await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.delete)));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(await db.taskDao.getAllTasks(), isEmpty);
      expect(find.byType(TaskDialog), findsNothing);
    });
  });

  group('Larger screens', () {
    const desktop = Size(1200, 800);

    testScreen('Shows a dialog that grows with the description up to the screen height', (tester) async {
      await db.taskDao.addTask(title: 'Short', projectHashId: projectHashId);
      await db.taskDao.addTask(title: 'Documented', description: longDescription, projectHashId: projectHashId);
      await pumpList(tester, desktop);

      await openTaskDialog(tester, 'Short');
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
      final shortHeight = dialogHeight(tester);
      expect(shortHeight, lessThan(desktop.height * 0.8));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await openTaskDialog(tester, 'Documented');
      expect(tester.takeException(), isNull);
      final longHeight = dialogHeight(tester);
      expect(longHeight, greaterThan(shortHeight));
      expect(longHeight, lessThanOrEqualTo(desktop.height));
      await tester.dragUntilVisible(find.textContaining('Line 80 of'), find.byType(SingleChildScrollView).last, const Offset(0, -300));
    });
  });

  testScreen('Selects the priority in the menu of its chip', (tester) async {
    await db.taskDao.addTask(title: 'Task', priority: 3, projectHashId: projectHashId);
    await pumpList(tester, const Size(600, 1000));
    await openTaskDialog(tester, 'Task');
    // A CalDav priority of 3 counts as high
    expect(find.text('High priority'), findsOneWidget);

    // Selecting the same level keeps the CalDav value
    await tester.tap(find.text('High priority'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'High'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await taskTitled('Task')).priority, 3);

    await openTaskDialog(tester, 'Task');
    await tester.tap(find.text('High priority'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, 'Low'));
    await tester.pumpAndSettle();
    expect(find.text('Low priority'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect((await taskTitled('Task')).priority, 9);
  });

  group('Markdown preview', () {
    const size = Size(600, 1000);
    const markdown = '# Setup\nInstall the **tools**\nthen run them\n\n- [x] Done step\n- [ ] Open step';

    Future<void> doubleTapAt(WidgetTester tester, Offset position) async {
      await tester.tapAt(position);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(position);
      await tester.pumpAndSettle();
    }

    TextStyle? styleOf(WidgetTester tester, String text) {
      final richText = tester.widget<RichText>(find.byWidgetPredicate((widget) => widget is RichText && widget.text.toPlainText().contains(text)).first);
      TextStyle? found;
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.text == text) found = span.style;
        return found == null;
      });
      return found;
    }

    testScreen('Opens an existing description rendered, keeping single line breaks', (tester) async {
      await db.taskDao.addTask(title: 'Task', description: markdown, projectHashId: projectHashId);
      await pumpList(tester, size);
      await openTaskDialog(tester, 'Task');

      expect(find.byType(MarkdownText), findsOneWidget);
      expect(description(), findsNothing);
      expect(find.text('Setup', findRichText: true), findsOneWidget);
      expect(find.textContaining('# Setup', findRichText: true), findsNothing);
      expect(styleOf(tester, 'tools')?.fontWeight, FontWeight.bold);
      // The line break is kept instead of joining the lines like Markdown does
      expect(find.textContaining('tools\nthen run them', findRichText: true), findsOneWidget);
      final preview = find.byType(MarkdownText);
      expect(find.descendant(of: preview, matching: find.byIcon(Icons.check_box)), findsOneWidget);
      expect(find.descendant(of: preview, matching: find.byIcon(Icons.check_box_outline_blank)), findsOneWidget);
    });

    group('Checklist', () {
      const checklist = 'Intro\n\n- [ ] Parent\n  - [ ] Child\n- [x] Last';

      Finder checkboxes() => find.descendant(
            of: find.byType(MarkdownText),
            matching: find.byWidgetPredicate((widget) => widget is Icon && (widget.icon == Icons.check_box || widget.icon == Icons.check_box_outline_blank)),
          );

      testScreen('Checkboxes react right away, and are saved with the task', (tester) async {
        await db.taskDao.addTask(title: 'Task', description: checklist, projectHashId: projectHashId);
        await pumpList(tester, size);
        await openTaskDialog(tester, 'Task');

        // Quickly after each other, which is not a double tap
        for (var i = 0; i < 3; i++) {
          final before = tester.widget<Icon>(checkboxes().at(i)).icon;
          await tester.tap(checkboxes().at(i));
          await tester.pump(const Duration(milliseconds: 50));
          expect(tester.widget<Icon>(checkboxes().at(i)).icon, isNot(before));
        }
        await tester.pumpAndSettle();
        expect(find.byType(MarkdownText), findsOneWidget);
        expect((await taskTitled('Task')).description, checklist);

        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect((await taskTitled('Task')).description, 'Intro\n\n- [x] Parent\n  - [x] Child\n- [ ] Last');
      });

      testScreen('Changes are discarded with Cancel', (tester) async {
        await db.taskDao.addTask(title: 'Task', description: checklist, projectHashId: projectHashId);
        await pumpList(tester, size);
        await openTaskDialog(tester, 'Task');
        await tester.tap(checkboxes().first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect((await taskTitled('Task')).description, checklist);
      });

      testScreen('Phones: a double tap below the description switches to writing, a single one does not', (tester) async {
        await db.taskDao.addTask(title: 'Task', description: checklist, projectHashId: projectHashId);
        await pumpList(tester, const Size(400, 800));
        await openTaskDialog(tester, 'Task');
        await tester.tapAt(const Offset(200, 780));
        await tester.pumpAndSettle(const Duration(milliseconds: 400));
        expect(find.byType(MarkdownText), findsOneWidget);
        await doubleTapAt(tester, const Offset(200, 780));
        expect(find.byType(MarkdownText), findsNothing);
        expect(description(), findsOneWidget);
      });
    });

    testScreen('Switches to writing with a double tap on the preview and back with the toggle', (tester) async {
      await db.taskDao.addTask(title: 'Task', description: markdown, projectHashId: projectHashId);
      await pumpList(tester, size);
      await openTaskDialog(tester, 'Task');

      await tester.tap(find.text('Setup', findRichText: true));
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.byType(MarkdownText), findsOneWidget);
      await doubleTapAt(tester, tester.getCenter(find.text('Setup', findRichText: true)));
      expect(find.byType(MarkdownText), findsNothing);
      expect(description(), findsOneWidget);
      expect(tester.widget<EditableText>(find.descendant(of: description(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);
      expect(find.text('Supports Markdown'), findsOneWidget);

      await tester.enterText(description(), 'Changed *text*');
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(styleOf(tester, 'text')?.fontStyle, FontStyle.italic);

      await tester.tap(find.text('Write'));
      await tester.pumpAndSettle();
      expect(description(), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect((await taskTitled('Task')).description, 'Changed *text*');
    });

    testScreen('Starts with writing for new tasks and tasks without description', (tester) async {
      await db.taskDao.addTask(title: 'Task', projectHashId: projectHashId);
      await pumpList(tester, size);
      await openTaskDialog(tester, 'Task');
      expect(description(), findsOneWidget);
      await tester.tap(find.text('Preview'));
      await tester.pumpAndSettle();
      expect(find.text('No description'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await openNewTaskDialog(tester);
      expect(description(), findsOneWidget);
    });

    for (final (name, size) in [('Phones', const Size(400, 800)), ('Larger screens', const Size(1200, 800))]) {
      testScreen('$name: switching between writing and the preview moves nothing', (tester) async {
        await db.taskDao.addTask(title: 'Task', description: 'Short **note**', projectHashId: projectHashId);
        await pumpList(tester, size);
        await openTaskDialog(tester, 'Task');

        // The text field or the preview, with its label and helper text
        Rect descriptionRect() => tester.getRect(find.ancestor(of: find.text('Description'), matching: find.byType(InputDecorator)).first);
        Rect toggleRect() => tester.getRect(find.byType(SegmentedButton<bool>));
        final previewRect = descriptionRect();
        final previewToggle = toggleRect();
        expect(find.text('Double tap to edit'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        expect(find.text('Supports Markdown'), findsOneWidget);
        expect(toggleRect(), previewToggle);
        expect(descriptionRect().top, moreOrLessEquals(previewRect.top));
        expect(descriptionRect().height, moreOrLessEquals(previewRect.height, epsilon: 0.5));
      });
    }

    testScreen('Uses the colors of the app theme', (tester) async {
      final theme = buildAppTheme(Brightness.dark);
      await db.taskDao.addTask(title: 'Task', description: 'Plain [link](https://example.com)', projectHashId: projectHashId);
      await pumpList(tester, size, theme: theme);
      await openTaskDialog(tester, 'Task');

      expect(styleOf(tester, 'Plain ')?.color, theme.colorScheme.onSurface);
      expect(styleOf(tester, 'link')?.color, theme.colorScheme.primary);
    });
  });
}
