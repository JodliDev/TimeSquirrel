import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';

/// Formatting that [MarkdownEditing.toggleLineStyle] adds to (or removes from) the start of lines
enum MarkdownLineStyle { heading, bulletList, numberedList, checklist, quote }

/// Edits of Markdown text, as done by [MarkdownToolbar]. Each one toggles: applied to text that already has the
/// formatting, it removes it again.
abstract final class MarkdownEditing {
  /// Any kind of list item: its indentation, then its marker (`- [ ] `, `- `, `1. `)
  static final _listItem = RegExp(r'^(\s*)([-*+] \[[ xX]\] |[-*+] |\d+[.)] )');
  static final _checklistItem = RegExp(r'^\s*[-*+] \[[ xX]\] ');
  static final _bulletItem = RegExp(r'^\s*[-*+] (?!\[[ xX]\] )');
  static final _numberedItem = RegExp(r'^\s*\d+[.)] ');
  static final _heading = RegExp(r'^(#{1,6}) ');

  /// The deepest heading that [toggleLineStyle] cycles through
  static const maxHeadingLevel = 3;
  static final _quote = RegExp(r'^> ?');

  /// The selection of [value] from start to end, or the end of the text if there is none
  static TextSelection _selectionOf(TextEditingValue value) {
    final selection = value.selection;
    if (!selection.isValid) return TextSelection.collapsed(offset: value.text.length);
    return TextSelection(baseOffset: selection.start, extentOffset: selection.end);
  }

  /// Wraps the selection in [marker] (e.g. `**` for bold). Without a selection, the cursor ends up between the markers.
  /// A selection that is already wrapped (inside or outside of it) is unwrapped.
  static TextEditingValue toggleInline(TextEditingValue value, String marker) {
    final text = value.text;
    final selection = _selectionOf(value);
    final before = text.substring(0, selection.start);
    final selected = text.substring(selection.start, selection.end);
    final after = text.substring(selection.end);
    final length = marker.length;

    if (selected.length >= 2 * length && selected.startsWith(marker) && selected.endsWith(marker)) {
      final inner = selected.substring(length, selected.length - length);
      return TextEditingValue(
        text: before + inner + after,
        selection: TextSelection(baseOffset: selection.start, extentOffset: selection.start + inner.length),
      );
    }
    if (before.endsWith(marker) && after.startsWith(marker)) {
      return TextEditingValue(
        text: before.substring(0, before.length - length) + selected + after.substring(length),
        selection: TextSelection(baseOffset: selection.start - length, extentOffset: selection.end - length),
      );
    }
    return TextEditingValue(
      text: '$before$marker$selected$marker$after',
      selection: TextSelection(baseOffset: selection.start + length, extentOffset: selection.end + length),
    );
  }

  /// Inline code, or a code block if the selection spans several lines
  static TextEditingValue toggleCode(TextEditingValue value) {
    final text = value.text;
    final selection = _selectionOf(value);
    final selected = text.substring(selection.start, selection.end);
    if (!selected.contains('\n')) return toggleInline(value, '`');

    final before = text.substring(0, selection.start);
    final after = text.substring(selection.end);
    // The fences need lines of their own
    final opening = '${before.isEmpty || before.endsWith('\n') ? '' : '\n'}```\n';
    final closing = '\n```${after.isEmpty || after.startsWith('\n') ? '' : '\n'}';
    final start = selection.start + opening.length;
    return TextEditingValue(
      text: before + opening + selected + closing + after,
      selection: TextSelection(baseOffset: start, extentOffset: start + selected.length),
    );
  }

  /// Turns the selection into a link: selected text becomes its label (and `url` is selected to be replaced), a
  /// selected web address becomes its target (and the cursor is placed in the empty label).
  static TextEditingValue insertLink(TextEditingValue value) {
    final text = value.text;
    final selection = _selectionOf(value);
    final before = text.substring(0, selection.start);
    final selected = text.substring(selection.start, selection.end);
    final after = text.substring(selection.end);

    final isAddress = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://\S+$').hasMatch(selected.trim());
    if (selected.isEmpty || isAddress) {
      final target = isAddress ? selected.trim() : 'url';
      return TextEditingValue(
        text: '$before[]($target)$after',
        selection: TextSelection.collapsed(offset: selection.start + 1),
      );
    }
    final urlStart = selection.start + selected.length + 3;
    return TextEditingValue(
      text: '$before[$selected](url)$after',
      selection: TextSelection(baseOffset: urlStart, extentOffset: urlStart + 3),
    );
  }

  static bool _hasStyle(String line, MarkdownLineStyle style) => switch (style) {
    MarkdownLineStyle.heading => _heading.hasMatch(line),
    MarkdownLineStyle.bulletList => _bulletItem.hasMatch(line),
    MarkdownLineStyle.numberedList => _numberedItem.hasMatch(line),
    MarkdownLineStyle.checklist => _checklistItem.hasMatch(line),
    MarkdownLineStyle.quote => _quote.hasMatch(line),
  };

  static String _removeStyle(String line, MarkdownLineStyle style) => switch (style) {
    MarkdownLineStyle.heading => line.replaceFirst(_heading, ''),
    MarkdownLineStyle.quote => line.replaceFirst(_quote, ''),
    // Keeps the indentation of the item
    _ => line.replaceFirstMapped(_listItem, (match) => match[1]!),
  };

  /// The level of the heading [line] (the number of `#`), or 0 if it is no heading
  static int _headingLevel(String line) => _heading.firstMatch(line)?[1]!.length ?? 0;

  /// [number] counts the lines that are changed, for numbered lists. [headingLevel] is the level of new headings
  static String _addStyle(String line, MarkdownLineStyle style, int number, int headingLevel) {
    // A list item becomes an item of the other kind, instead of getting a second marker
    final listItem = _listItem.firstMatch(line);
    final indentation = listItem?[1] ?? '';
    final content = listItem == null ? line : line.substring(listItem.end);
    return switch (style) {
      MarkdownLineStyle.heading => '${'#' * headingLevel} ${line.replaceFirst(_heading, '')}',
      MarkdownLineStyle.quote => '> $line',
      MarkdownLineStyle.bulletList => '$indentation- $content',
      MarkdownLineStyle.numberedList => '$indentation$number. $content',
      MarkdownLineStyle.checklist => '$indentation- [ ] $content',
    };
  }

  /// Adds [style] to every line of the selection (or the line of the cursor), or removes it if all of them already
  /// have it. Empty lines inside of a selection are left out.
  ///
  /// Headings cycle through their levels instead (none, `#`, `##`, `###` up to [maxHeadingLevel], none again): all
  /// lines get the level that follows the level of the first one.
  static TextEditingValue toggleLineStyle(TextEditingValue value, MarkdownLineStyle style) {
    final text = value.text;
    final selection = _selectionOf(value);
    // A selection that ends at the start of a line (e.g. after selecting whole lines) does not include that line
    final end = !selection.isCollapsed && text[selection.end - 1] == '\n' ? selection.end - 1 : selection.end;
    final blockStart = selection.start == 0 ? 0 : text.lastIndexOf('\n', selection.start - 1) + 1;
    final newlineAfter = text.indexOf('\n', end);
    final blockEnd = newlineAfter == -1 ? text.length : newlineAfter;

    final lines = text.substring(blockStart, blockEnd).split('\n');
    bool isChanged(String line) => lines.length == 1 || line.trim().isNotEmpty;
    final changedLines = lines.where(isChanged);
    final bool remove;
    var headingLevel = 0;
    if (style == MarkdownLineStyle.heading) {
      final level = _headingLevel(changedLines.first);
      headingLevel = level >= maxHeadingLevel ? 0 : level + 1;
      remove = headingLevel == 0;
    } else {
      remove = changedLines.every((line) => _hasStyle(line, style));
    }
    var number = 0;
    final newLines = [
      for (final line in lines)
        if (!isChanged(line)) line
        else if (remove) _removeStyle(line, style)
        else _addStyle(line, style, ++number, headingLevel),
    ];
    final newBlock = newLines.join('\n');

    final TextSelection newSelection;
    if (selection.isCollapsed) {
      final offset = selection.start + newBlock.length - (blockEnd - blockStart);
      newSelection = TextSelection.collapsed(offset: offset.clamp(blockStart, blockStart + newBlock.length));
    } else {
      newSelection = TextSelection(baseOffset: blockStart, extentOffset: blockStart + newBlock.length);
    }
    return TextEditingValue(
      text: text.replaceRange(blockStart, blockEnd, newBlock),
      selection: newSelection,
    );
  }
}

/// Continues lists (and quotes) when a line break is typed at the end of an item: the new line starts with the next
/// marker (the next number, or an open checkbox). A line break on an empty item ends the list instead.
class MarkdownListContinuation extends TextInputFormatter {
  static final _continued = RegExp(r'^(\s*)(?:([-*+]) \[[ xX]\] |([-*+]) |(\d+)([.)]) |> )');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final oldSelection = oldValue.selection;
    if (!oldSelection.isValid || !oldSelection.isCollapsed) return newValue;
    final offset = oldSelection.start;
    // Only a single line break typed at the cursor
    if (newValue.text != oldValue.text.replaceRange(offset, offset, '\n') ||
        newValue.selection != TextSelection.collapsed(offset: offset + 1)) {
      return newValue;
    }

    final text = oldValue.text;
    final lineStart = offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;
    final match = _continued.firstMatch(text.substring(lineStart, offset));
    if (match == null) return newValue;

    final lineEnd = text.indexOf('\n', offset);
    final isEmptyItem = match.end == offset - lineStart && text.substring(offset, lineEnd == -1 ? text.length : lineEnd).trim().isEmpty;
    if (isEmptyItem) {
      return TextEditingValue(
        text: text.replaceRange(lineStart, offset, ''),
        selection: TextSelection.collapsed(offset: lineStart),
      );
    }

    final indentation = match[1]!;
    final String marker;
    if (match[2] != null) {
      marker = '${match[2]} [ ] ';
    } else if (match[3] != null) {
      marker = '${match[3]} ';
    } else if (match[4] != null) {
      marker = '${int.parse(match[4]!) + 1}${match[5]} ';
    } else {
      marker = '> ';
    }
    final insertion = '\n$indentation$marker';
    return TextEditingValue(
      text: text.replaceRange(offset, offset, insertion),
      selection: TextSelection.collapsed(offset: offset + insertion.length),
    );
  }
}

/// Buttons that format the Markdown text of [controller] (see [MarkdownEditing]).
/// Taps on it count as taps inside of the text field, which keeps its focus (and the keyboard on phones).
///
/// Outlined like a compact [SegmentedButton] (which it is shown next to in the task dialog). It is as wide as its
/// buttons, and scrolls if there is less space.
class MarkdownToolbar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;

  const MarkdownToolbar({super.key, required this.controller, required this.focusNode});

  void _apply(TextEditingValue Function(TextEditingValue value) edit) {
    controller.value = edit(controller.value);
    focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget button(IconData icon, String tooltip, TextEditingValue Function(TextEditingValue value) edit) => IconButton(
      icon: Icon(icon),
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      onPressed: () => _apply(edit),
    );
    Widget lineButton(IconData icon, String tooltip, MarkdownLineStyle style) =>
        button(icon, tooltip, (value) => MarkdownEditing.toggleLineStyle(value, style));

    final theme = Theme.of(context);
    // The border of segmented buttons in the app theme, or the default of Material
    final side = theme.segmentedButtonTheme.style?.side?.resolve(const {}) ?? BorderSide(color: theme.colorScheme.outline);
    return TextFieldTapRegion(
      child: Container(
        // The height of a compact SegmentedButton (without the padding of its tap target)
        height: 40 + VisualDensity.compact.baseSizeAdjustment.dy,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        clipBehavior: Clip.antiAlias,
        decoration: const ShapeDecoration(shape: StadiumBorder()),
        // On top, so that scrolled buttons do not cover it
        foregroundDecoration: ShapeDecoration(shape: StadiumBorder(side: side)),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(Icons.format_bold, l10n.markdownBold, (value) => MarkdownEditing.toggleInline(value, '**')),
              button(Icons.format_italic, l10n.markdownItalic, (value) => MarkdownEditing.toggleInline(value, '_')),
              lineButton(Icons.title, l10n.markdownHeading, MarkdownLineStyle.heading),
              lineButton(Icons.format_list_bulleted, l10n.markdownBulletList, MarkdownLineStyle.bulletList),
              lineButton(Icons.format_list_numbered, l10n.markdownNumberedList, MarkdownLineStyle.numberedList),
              lineButton(Icons.checklist, l10n.markdownChecklist, MarkdownLineStyle.checklist),
              button(Icons.link, l10n.markdownLink, MarkdownEditing.insertLink),
              button(Icons.code, l10n.markdownCode, MarkdownEditing.toggleCode),
              lineButton(Icons.format_quote, l10n.markdownQuote, MarkdownLineStyle.quote),
            ],
          ),
        ),
      ),
    );
  }
}
