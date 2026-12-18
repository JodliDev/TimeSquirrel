import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/theme.dart';
import 'package:time_squirrel_client/widgets/markdown_toolbar.dart';
import 'package:time_squirrel_client/widgets/task_list.dart';

import 'helpers/screen_test_helpers.dart';

/// Text with the selection marked: `«` and `»` around a selection, or `|` at the cursor
TextEditingValue marked(String text) {
  final cursor = text.indexOf('|');
  if (cursor != -1) {
    return TextEditingValue(text: text.replaceFirst('|', ''), selection: TextSelection.collapsed(offset: cursor));
  }
  final start = text.indexOf('«');
  final end = text.indexOf('»') - 1;
  return TextEditingValue(
    text: text.replaceFirst('«', '').replaceFirst('»', ''),
    selection: TextSelection(baseOffset: start, extentOffset: end),
  );
}

/// The opposite of [marked]
String mark(TextEditingValue value) {
  final selection = value.selection;
  final text = value.text;
  if (selection.isCollapsed) return text.replaceRange(selection.start, selection.start, '|');
  return '${text.substring(0, selection.start)}«${text.substring(selection.start, selection.end)}»${text.substring(selection.end)}';
}

void main() {
  group('Inline formatting', () {
    String bold(String text) => mark(MarkdownEditing.toggleInline(marked(text), '**'));

    test('Wraps the selection and keeps it selected', () {
      expect(bold('Some «words» here'), 'Some **«words»** here');
    });

    test('Places the cursor between the markers without a selection', () {
      expect(bold('Some |'), 'Some **|**');
    });

    test('Unwraps a selection that is wrapped inside or outside of it', () {
      expect(bold('Some **«words»** here'), 'Some «words» here');
      expect(bold('Some «**words**» here'), 'Some «words» here');
      expect(bold('**|**'), '|');
    });

    test('Code becomes a block on lines of its own if the selection spans several lines', () {
      expect(mark(MarkdownEditing.toggleCode(marked('Run «this»'))), 'Run `«this»`');
      expect(mark(MarkdownEditing.toggleCode(marked('Run: «a\nb» now'))), 'Run: \n```\n«a\nb»\n```\n now');
      expect(mark(MarkdownEditing.toggleCode(marked('«a\nb»'))), '```\n«a\nb»\n```');
    });

    test('Links use selected text as label and a selected address as target', () {
      String link(String text) => mark(MarkdownEditing.insertLink(marked(text)));
      expect(link('See «the docs»'), 'See [the docs](«url»)');
      expect(link('See «https://example.com/a?b=c»'), 'See [|](https://example.com/a?b=c)');
      expect(link('See |'), 'See [|](url)');
    });
  });

  group('Line formatting', () {
    String toggle(String text, MarkdownLineStyle style) => mark(MarkdownEditing.toggleLineStyle(marked(text), style));

    test('Adds the style to the line of the cursor and keeps the cursor in place', () {
      expect(toggle('First\nSec|ond\nThird', MarkdownLineStyle.bulletList), 'First\n- Sec|ond\nThird');
      expect(toggle('|', MarkdownLineStyle.checklist), '- [ ] |');
      expect(toggle('Title|', MarkdownLineStyle.heading), '# Title|');
      expect(toggle('Said|', MarkdownLineStyle.quote), '> Said|');
    });

    test('Removes the style if the line already has it', () {
      expect(toggle('- Item|', MarkdownLineStyle.bulletList), 'Item|');
      expect(toggle('  - [x] Done|', MarkdownLineStyle.checklist), '  Done|');
      expect(toggle('- |Item', MarkdownLineStyle.bulletList), '|Item');
    });

    test('Changes every selected line, numbered, and skips empty ones', () {
      expect(toggle('Intro\n«One\n\nTwo»\nEnd', MarkdownLineStyle.numberedList), 'Intro\n«1. One\n\n2. Two»\nEnd');
      // Selecting whole lines ends at the start of the next one, which is left out
      expect(toggle('«One\nTwo\n»Three', MarkdownLineStyle.bulletList), '«- One\n- Two»\nThree');
    });

    test('Cycles through the heading levels up to 3', () {
      expect(toggle('Title|', MarkdownLineStyle.heading), '# Title|');
      expect(toggle('# Title|', MarkdownLineStyle.heading), '## Title|');
      expect(toggle('## |Title', MarkdownLineStyle.heading), '### |Title');
      expect(toggle('### Title|', MarkdownLineStyle.heading), 'Title|');
      // Deeper levels (e.g. from CalDav) end the cycle as well
      expect(toggle('##### Title|', MarkdownLineStyle.heading), 'Title|');
    });

    test('Gives all selected lines the heading level after the one of the first line', () {
      expect(toggle('«# One\nTwo\n### Three»', MarkdownLineStyle.heading), '«## One\n## Two\n## Three»');
      expect(toggle('«### One\n# Two»', MarkdownLineStyle.heading), '«One\nTwo»');
    });

    test('Removes the style only if all lines have it', () {
      expect(toggle('«- One\nTwo»', MarkdownLineStyle.bulletList), '«- One\n- Two»');
      expect(toggle('«- One\n- Two»', MarkdownLineStyle.bulletList), '«One\nTwo»');
    });

    test('Turns list items into the other kind of list instead of adding a second marker', () {
      expect(toggle('«- One\n  * Two»', MarkdownLineStyle.checklist), '«- [ ] One\n  - [ ] Two»');
      expect(toggle('«- [x] One\n- [ ] Two»', MarkdownLineStyle.numberedList), '«1. One\n2. Two»');
    });
  });

  group('List continuation', () {
    final formatter = MarkdownListContinuation();

    /// Types a line break at the cursor of [text]
    String enter(String text) {
      final oldValue = marked(text);
      final offset = oldValue.selection.start;
      final newValue = TextEditingValue(
        text: oldValue.text.replaceRange(offset, offset, '\n'),
        selection: TextSelection.collapsed(offset: offset + 1),
      );
      return mark(formatter.formatEditUpdate(oldValue, newValue));
    }

    test('Starts the next item of the list', () {
      expect(enter('- One|'), '- One\n- |');
      expect(enter('  * One|'), '  * One\n  * |');
      expect(enter('- [x] Done|'), '- [x] Done\n- [ ] |');
      expect(enter('9. Nine|\n10. Ten'), '9. Nine\n10. |\n10. Ten');
      expect(enter('1) One|'), '1) One\n2) |');
      expect(enter('> Quote|'), '> Quote\n> |');
    });

    test('Ends the list on an empty item', () {
      expect(enter('- One\n- |'), '- One\n|');
      expect(enter('- One\n  - [ ] |'), '- One\n|');
    });

    test('Leaves other line breaks alone', () {
      expect(enter('Text|'), 'Text\n|');
      expect(enter('-Not a list|'), '-Not a list\n|');
      // Pasted text with a line break
      final oldValue = marked('- One|');
      const pasted = TextEditingValue(text: '- One\nTwo', selection: TextSelection.collapsed(offset: 9));
      expect(formatter.formatEditUpdate(oldValue, pasted), pasted);
    });
  });

  group('Task dialog', () {
    late AppDatabase db;
    late String projectHashId;

    setUp(() async {
      db = createTestDatabase();
      projectHashId = await addTestProject(db, name: 'Work', color: Colors.teal);
    });

    Finder description() => find.widgetWithText(TextFormField, 'Description');

    Future<void> openNewTask(WidgetTester tester, Size size) async {
      setScreenSize(tester, size);
      await pumpScreen(tester, Scaffold(body: SingleChildScrollView(child: TaskList(projectHashId: projectHashId))), db: db, premium: true);
      await tester.tap(find.text('Add Task'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Task');
    }

    String descriptionText(WidgetTester tester) =>
        tester.widget<EditableText>(find.descendant(of: description(), matching: find.byType(EditableText))).controller.text;

    for (final (name, size) in [('Phones', const Size(400, 800)), ('Larger screens', const Size(1200, 800))]) {
      testScreen('$name: formats the description, continues lists and hides the toolbar in the preview', (tester) async {
        await openNewTask(tester, size);
        expect(find.byType(MarkdownToolbar), findsOneWidget);

        await tester.tap(description());
        await tester.tap(find.byTooltip('Checklist'));
        await tester.pump();
        await tester.enterText(description(), '- [ ] Buy milk');
        await tester.testTextInput.receiveAction(TextInputAction.newline);
        await tester.pump();
        // The text field (and the keyboard) keeps the focus
        expect(tester.widget<EditableText>(find.descendant(of: description(), matching: find.byType(EditableText))).focusNode.hasFocus, isTrue);

        bool isToolbarVisible() =>
            tester.widget<Visibility>(find.ancestor(of: find.byType(MarkdownToolbar), matching: find.byType(Visibility)).first).visible;
        expect(isToolbarVisible(), isTrue);
        // Only icons on phones
        expect(find.text('Preview'), size.width < 600 ? findsNothing : findsOneWidget);
        await tester.tap(find.byIcon(Icons.visibility_outlined));
        await tester.pumpAndSettle();
        expect(isToolbarVisible(), isFalse);
        await tester.tap(find.byIcon(Icons.edit_outlined));
        await tester.pumpAndSettle();
        expect(isToolbarVisible(), isTrue);

        await tester.tap(find.widgetWithText(FilledButton, 'Add'));
        await tester.pumpAndSettle();
        expect((await db.taskDao.getAllTasks()).single.description, '- [ ] Buy milk');
      });
    }

    testScreen('The toolbar is outlined like the toggle next to it', (tester) async {
      final theme = buildAppTheme();
      setScreenSize(tester, const Size(1200, 800));
      await pumpScreen(tester, Scaffold(body: TaskList(projectHashId: projectHashId)), db: db, theme: theme);
      await tester.tap(find.text('Add Task'));
      await tester.pumpAndSettle();

      final toolbar = find.descendant(of: find.byType(MarkdownToolbar), matching: find.byType(Container)).first;
      final border = (tester.widget<Container>(toolbar).foregroundDecoration! as ShapeDecoration).shape as StadiumBorder;
      expect(border.side.color, theme.colorScheme.primary);
      // A compact SegmentedButton is 32 high, centered in its tap target of 40
      final toggle = tester.getRect(find.byType(SegmentedButton<bool>));
      expect(tester.getRect(toolbar).height, 32);
      expect(tester.getRect(toolbar).center.dy, toggle.center.dy);
    });

    testScreen('Continues a list typed in the description', (tester) async {
      await openNewTask(tester, const Size(1200, 800));
      await tester.tap(description());
      await tester.pump();
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: '1. One', selection: TextSelection.collapsed(offset: 6)));
      await tester.pump();
      tester.testTextInput.updateEditingValue(const TextEditingValue(text: '1. One\n', selection: TextSelection.collapsed(offset: 7)));
      await tester.pump();
      expect(descriptionText(tester), '1. One\n2. ');
    });
  });
}
