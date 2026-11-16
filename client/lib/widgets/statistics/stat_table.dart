import 'package:material_ui/material_ui.dart';

/// A row of a [StatTable]. [color] is shown as a dot in front of the [label], e.g. the color of a project.
class StatTableRow {
  final String label;
  final Color? color;
  final List<String> cells;

  const StatTableRow({required this.label, this.color, required this.cells});
}

/// Table with a label column followed by right aligned value columns. Scrolls horizontally if it does not fit.
class StatTable extends StatelessWidget {
  final List<String> columns;
  final List<StatTableRow> rows;

  /// Row shown in bold below all other rows, e.g. the totals.
  final StatTableRow? footer;

  const StatTable({super.key, required this.columns, required this.rows, this.footer});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final headerStyle = theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final cellStyle = theme.textTheme.bodyMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final footerStyle = cellStyle?.copyWith(fontWeight: FontWeight.w600);
    final divider = BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6));

    Widget padded(Widget child, {bool alignEnd = true}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Align(alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft, child: child),
    );

    TableRow buildRow(StatTableRow row, TextStyle? style, {BorderSide? top}) => TableRow(
      decoration: BoxDecoration(border: Border(bottom: divider, top: top ?? BorderSide.none)),
      children: [
        padded(
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (row.color != null) ...[
                CircleAvatar(backgroundColor: row.color, radius: 5),
                const SizedBox(width: 8),
              ],
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: Text(row.label, style: style, overflow: TextOverflow.ellipsis),
              ),
            ],
          ),
          alignEnd: false,
        ),
        for (final cell in row.cells) padded(Text(cell, style: style)),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: constraints.maxWidth),
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            columnWidths: const {0: IntrinsicColumnWidth(flex: 1)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(
                decoration: BoxDecoration(border: Border(bottom: divider)),
                children: [
                  for (final (index, column) in columns.indexed) padded(Text(column, style: headerStyle), alignEnd: index > 0),
                ],
              ),
              for (final row in rows) buildRow(row, cellStyle),
              if (footer != null) buildRow(footer!, footerStyle, top: divider),
            ],
          ),
        ),
      ),
    );
  }
}
