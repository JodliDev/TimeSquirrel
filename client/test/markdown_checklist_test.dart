import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/widgets/markdown_checklist.dart';

void main() {
  test('Finds the items, nested ones before the item that contains them', () {
    expect(MarkdownChecklist.itemsOf('Text\n- item'), isEmpty);
    expect(MarkdownChecklist.itemsOf('- [ ] A\n- [x] B\n* [X] C\n\n1. [ ] D'), [false, true, true, false]);
    expect(MarkdownChecklist.itemsOf('- [ ] Parent\n  - [x] Child'), [true, false]);
  });

  test('Toggles only the item', () {
    const text = '- [ ] Same\n- [ ] Same\n- [x] Last [ ] ';
    expect(MarkdownChecklist.toggle(text, 1), '- [ ] Same\n- [x] Same\n- [x] Last [ ] ');
    expect(MarkdownChecklist.toggle(text, 2), '- [ ] Same\n- [ ] Same\n- [ ] Last [ ] ');
    expect(MarkdownChecklist.toggle(text, 3), isNull);
    expect(MarkdownChecklist.toggle('- [ ] Parent\n  - [ ] Child', 0), '- [ ] Parent\n  - [x] Child');
    expect(MarkdownChecklist.toggle('- [ ] Parent\n  - [ ] Child', 1), '- [x] Parent\n  - [ ] Child');
  });

  test('Ignores code blocks, and supports quotes and Windows line breaks', () {
    expect(MarkdownChecklist.toggle('```\n- [ ] Code\n```\n\n- [ ] Item', 0), '```\n- [ ] Code\n```\n\n- [x] Item');
    expect(MarkdownChecklist.toggle('> - [ ] Quoted', 0), '> - [x] Quoted');
    expect(MarkdownChecklist.toggle('- [ ] A\r\n- [ ] B', 1), '- [ ] A\r\n- [x] B');
  });
}
