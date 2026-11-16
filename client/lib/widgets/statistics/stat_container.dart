import 'package:material_ui/material_ui.dart';

import '../../l10n/gen_l10n/app_localizations.dart';

/// Lays out [children] in a single column, or in [columns] columns on wide screens.
class StatGrid extends StatelessWidget {
  final List<Widget> children;
  final int columns;
  final double minColumnWidth;
  final double spacing;

  const StatGrid({
    super.key,
    required this.children,
    this.columns = 2,
    this.minColumnWidth = 450,
    this.spacing = 12,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        var count = columns;
        while (count > 1 && (constraints.maxWidth - (count - 1) * spacing) / count < minColumnWidth) {
          count--;
        }
        final width = (constraints.maxWidth - (count - 1) * spacing) / count;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final child in children) SizedBox(width: width, child: child),
          ],
        );
      },
    );
  }
}

/// A card with a [title] containing a chart or table.
class StatCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;

  const StatCard({super.key, required this.title, this.subtitle, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            if (subtitle != null)
              Text(subtitle!, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// A single key figure, e.g. the tracked time of a period.
class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String? description;
  final IconData? icon;
  final double width;

  const StatTile({
    super.key,
    required this.label,
    required this.value,
    this.description,
    this.icon,
    this.width = 170,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(width: 6),
                  ],
                  Expanded(child: Text(label, style: mutedStyle, overflow: TextOverflow.ellipsis)),
                ],
              ),
              const SizedBox(height: 4),
              description == null
                ? Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600))
                : Tooltip(
                  message: description,
                  child: Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A row of [StatTile]s that wraps on narrow screens.
class StatTileRow extends StatelessWidget {
  final List<StatTile> tiles;

  const StatTileRow({super.key, required this.tiles});

  @override
  Widget build(BuildContext context) {
    return Wrap(spacing: 12, runSpacing: 12, children: tiles, alignment: WrapAlignment.center,);
  }
}

typedef LegendEntry = ({Color color, String label});

/// Legend of the series of a chart.
class ChartLegend extends StatelessWidget {
  final List<LegendEntry> entries;

  const ChartLegend({super.key, required this.entries});

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      children: [
        for (final entry in entries)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: entry.color, borderRadius: BorderRadius.circular(3)),
              ),
              const SizedBox(width: 6),
              Flexible(child: Text(entry.label, style: style, overflow: TextOverflow.ellipsis)),
            ],
          ),
      ],
    );
  }
}

/// Placeholder shown instead of a chart without data.
class NoStatData extends StatelessWidget {
  final double height;

  const NoStatData({super.key, this.height = 120});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: height,
      child: Center(
        child: Text(
          AppLocalizations.of(context)!.noDataForPeriod,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}
