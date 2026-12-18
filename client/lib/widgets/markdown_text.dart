import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders [data] as (GitHub flavoured) Markdown in the style of the app, e.g. the description of a Task entry.
///
/// Single line breaks are kept, so text that was written without Markdown in mind (e.g. in a CalDav client) looks
/// like it was typed. Links open in the browser (or the app that handles them).
class MarkdownText extends StatelessWidget {
  final String data;

  const MarkdownText(this.data, {super.key});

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

  @override
  Widget build(BuildContext context) {
    return MarkdownBody(
      data: data,
      styleSheet: styleSheet(Theme.of(context)),
      softLineBreak: true,
      onTapLink: (text, href, title) => _openLink(href),
    );
  }
}
