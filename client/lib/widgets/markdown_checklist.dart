import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

/// Finds and toggles the checklist items (`- [ ] item`) of Markdown text.
///
/// Items are identified by their index in the order flutter_markdown_plus builds their checkboxes, which is not the
/// order of the lines: the items of a nested list come before the item that contains them.
abstract final class MarkdownChecklist {
  /// Where the checkbox of an item could be. Not all of them are items (e.g. inside of a code block)
  static final _candidate = RegExp(r'^[ \t>*+\-\d.)]*\[([ xX])\](?=\s)', multiLine: true);

  /// Whether each checklist item of [text] is checked
  static List<bool> itemsOf(String text) {
    // Most texts have no checklist
    if (!_candidate.hasMatch(text)) return const [];
    // Parsed like MarkdownBody does
    final document = md.Document(extensionSet: md.ExtensionSet.gitHubFlavored, encodeHtml: false);
    final items = <bool>[];
    void visit(md.Node node) {
      if (node is! md.Element) return;
      final children = node.children ?? const <md.Node>[];
      children.forEach(visit);
      final first = children.firstOrNull;
      if (node.tag == 'li' && first is md.Element && first.attributes['type'] == 'checkbox') {
        items.add(first.attributes.containsKey('checked'));
      }
    }

    document.parseLines(const LineSplitter().convert(text)).forEach(visit);
    return items;
  }

  /// Checks or unchecks the item with [index] (see [itemsOf]). Only the character between the brackets changes.
  /// Returns null if there is no such item.
  static String? toggle(String text, int index) {
    final expected = itemsOf(text);
    if (index < 0 || index >= expected.length) return null;
    expected[index] = !expected[index];

    // The parser does not tell the position of an item, so the right one is found by its effect
    for (final match in _candidate.allMatches(text)) {
      final position = match.end - 2;
      final toggled = text.replaceRange(position, position + 1, match[1] == ' ' ? 'x' : ' ');
      final items = itemsOf(toggled);
      if (items.length == expected.length && Iterable.generate(items.length).every((i) => items[i] == expected[i])) {
        return toggled;
      }
    }
    return null;
  }
}
