import 'package:flutter/gestures.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'markdown_checklist.dart';

/// Renders [data] as (GitHub flavoured) Markdown in the style of the app, e.g. the description of a Task entry.
///
/// Single line breaks are kept, so text that was written without Markdown in mind (e.g. in a CalDav client) looks
/// like it was typed. Links open in the browser (or the app that handles them).
///
/// If [onToggleItem] is set, the checkboxes of checklist items can be tapped. It is called with the index of the item
/// (see [MarkdownChecklist]).
class MarkdownText extends StatelessWidget {
  final String data;
  final ValueChanged<int>? onToggleItem;

  const MarkdownText(this.data, {super.key, this.onToggleItem});

  /// flutter_markdown_plus reads the theme of flutter/material, which is not the theme of the app (material_ui).
  /// So every style is set here: the fallback of the package is only used for what is left out.
  static MarkdownStyleSheet styleSheet(ThemeData theme) {
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final body = textTheme.bodyLarge!.copyWith(color: colorScheme.onSurface);
    final codeBackground = colorScheme.surfaceContainerHighest;
    final heading = body.copyWith(fontWeight: FontWeight.w600);
    return MarkdownStyleSheet(
      a: TextStyle(color: colorScheme.primary, decoration: TextDecoration.underline, decorationColor: colorScheme.primary),
      p: body,
      pPadding: EdgeInsets.zero,
      code: body.copyWith(
        backgroundColor: codeBackground,
        fontFamily: 'monospace',
        fontSize: body.fontSize! * 0.85,
      ),
      h1: textTheme.headlineSmall?.copyWith(color: colorScheme.onSurface),
      h1Padding: const EdgeInsets.only(top: 4),
      h2: textTheme.titleLarge?.copyWith(color: colorScheme.onSurface),
      h2Padding: const EdgeInsets.only(top: 4),
      h3: textTheme.titleMedium?.copyWith(color: colorScheme.onSurface, fontWeight: FontWeight.w600),
      h3Padding: EdgeInsets.zero,
      h4: heading,
      h4Padding: EdgeInsets.zero,
      h5: heading,
      h5Padding: EdgeInsets.zero,
      h6: heading,
      h6Padding: EdgeInsets.zero,
      em: const TextStyle(fontStyle: FontStyle.italic),
      strong: const TextStyle(fontWeight: FontWeight.bold),
      del: const TextStyle(decoration: TextDecoration.lineThrough),
      blockquote: body.copyWith(color: colorScheme.onSurfaceVariant),
      img: body,
      checkbox: body.copyWith(color: colorScheme.primary),
      blockSpacing: 8,
      listIndent: 24,
      listBullet: body,
      listBulletPadding: const EdgeInsets.only(right: 4),
      tableHead: body.copyWith(fontWeight: FontWeight.w600),
      tableBody: body,
      tableHeadAlign: TextAlign.start,
      tablePadding: const EdgeInsets.only(bottom: 4),
      tableBorder: TableBorder.all(color: colorScheme.outlineVariant),
      tableColumnWidth: const IntrinsicColumnWidth(),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      tableCellsDecoration: const BoxDecoration(),
      blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      blockquoteDecoration: BoxDecoration(
        border: Border(left: BorderSide(color: colorScheme.outline, width: 3)),
      ),
      codeblockPadding: const EdgeInsets.all(8),
      codeblockDecoration: BoxDecoration(
        color: codeBackground,
        borderRadius: BorderRadius.circular(4),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
    );
  }

  static Future<void> _openLink(String? href) async {
    final uri = href == null ? null : Uri.tryParse(href);
    // Relative links have no target outside of the text
    if (uri == null || !uri.hasScheme) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Checkbox of a checklist item that is easier to hit than the one of the package
  static Widget _buildCheckbox(ThemeData theme, bool isChecked, VoidCallback onTap) {
    return Semantics(
      checked: isChecked,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            _ImmediateTapRecognizer: GestureRecognizerFactoryWithHandlers<_ImmediateTapRecognizer>(
              _ImmediateTapRecognizer.new,
              (recognizer) => recognizer.onTap = onTap,
            ),
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            // The package aligns the bottom of the icon with the baseline of the text, this centers it on the line
            child: Transform.translate(
              offset: const Offset(0, 5),
              child: Icon(
                isChecked ? Icons.check_box : Icons.check_box_outline_blank,
                size: 22,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onToggleItem = this.onToggleItem;
    final itemCount = onToggleItem == null ? 0 : MarkdownChecklist.itemsOf(data).length;
    final isInteractive = onToggleItem != null && itemCount > 0;
    var builtItems = 0;
    return MarkdownBody(
      data: data,
      styleSheet: isInteractive ? styleSheet(theme).copyWith(listIndent: 36) : styleSheet(theme),
      checkboxBuilder: isInteractive
          ? (isChecked) {
              // The package only tells the state. It may build the same text again, starting with the first item
              final index = builtItems++ % itemCount;
              return _buildCheckbox(theme, isChecked, () => onToggleItem(index));
            }
          : null,
      softLineBreak: true,
      onTapLink: (text, href, title) => _openLink(href),
    );
  }
}

/// Recognizes a tap as soon as the finger is lifted. Otherwise a parent that waits for a double tap delays every tap,
/// and checking two items quickly would count as a double tap.
class _ImmediateTapRecognizer extends TapGestureRecognizer {
  @override
  void handlePrimaryPointer(PointerEvent event) {
    super.handlePrimaryPointer(event);
    if (event is PointerUpEvent) resolve(GestureDisposition.accepted);
  }
}
