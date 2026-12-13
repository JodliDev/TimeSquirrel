import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../methods.dart';
import '../../statistics/statistics.dart';
import 'stat_container.dart';

/// A part of a bar. Several segments are stacked on top of each other.
typedef BarSegment = ({Color color, Duration duration, String label});

/// A group of bars that share one label on the x-axis.
class BarGroup {
  final String label;

  /// The bars of this group, each consisting of stacked segments.
  final List<List<BarSegment>> bars;

  const BarGroup(this.label, this.bars);
}

/// A series of a [DurationLineChart].
typedef LineSeries = ({String label, Color color, List<Duration> values, bool dashed});

const double _chartHeight = 220;
const _barRadius = Radius.circular(4);

/// Shared look of the axes and grid of all duration charts.
class _DurationAxes {
  final ThemeData theme;
  final List<String> labels;
  final double width;

  _DurationAxes(this.theme, this.labels, this.width);

  TextStyle? get _labelStyle => theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);

  FlTitlesData get titles => FlTitlesData(
    topTitles: const AxisTitles(),
    rightTitles: const AxisTitles(),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 36,
        getTitlesWidget: (value, meta) {
          if (value == meta.max && value != 0) return const SizedBox.shrink();
          final text = value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);
          return SideTitleWidget(meta: meta, child: Text('$text h', style: _labelStyle));
        },
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 24,
        interval: 1,
        getTitlesWidget: (value, meta) {
          final index = value.toInt();
          // Skip labels that would not fit next to each other
          final labelWidth = 80;
          final step = max(1, (labels.length * labelWidth / max(1, width - labelWidth)).ceil());
          if (index < 0 || index >= labels.length || index % step != 0 || value != index) {
            return const SizedBox.shrink();
          }
          return SideTitleWidget(meta: meta, child: Text(labels[index], style: _labelStyle));
        },
      ),
    ),
  );

  FlGridData get grid => FlGridData(
    drawVerticalLine: false,
    getDrawingHorizontalLine: (_) => FlLine(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5), strokeWidth: 1),
  );

  Color get tooltipColor => theme.colorScheme.inverseSurface;

  TextStyle get tooltipStyle => TextStyle(color: theme.colorScheme.onInverseSurface, fontSize: 12);
}

/// Bar chart of durations. Supports stacked bars and multiple bars per group.
class DurationBarChart extends StatelessWidget {
  final List<BarGroup> groups;
  final List<LegendEntry> legend;
  final double height;

  const DurationBarChart({super.key, required this.groups, this.legend = const [], this.height = _chartHeight});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHours = groups
        .expand((group) => group.bars)
        .map((bar) => bar.fold(0.0, (sum, segment) => sum + Statistics.hours(segment.duration)))
        .fold(0.0, max);
    if (maxHours == 0) return NoStatData(height: height);
    // Stacked segments are separated by a small gap in the color of the surface
    final gap = maxHours * 0.01;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final axes = _DurationAxes(theme, [for (final group in groups) group.label], constraints.maxWidth);
              final barsPerGroup = groups.map((group) => group.bars.length).fold(1, max);
              final barWidth = ((constraints.maxWidth - 36) / groups.length / barsPerGroup * 0.6).clamp(2.0, 28.0);

              return BarChart(
                BarChartData(
                  maxY: maxHours * 1.1,
                  titlesData: axes.titles,
                  gridData: axes.grid,
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => axes.tooltipColor,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final segments = groups[groupIndex].bars[rodIndex].where((s) => s.duration > Duration.zero);
                        return BarTooltipItem(
                          [
                            groups[groupIndex].label,
                            for (final segment in segments) '${segment.label}: ${formatDuration(segment.duration)}',
                          ].join('\n'),
                          axes.tooltipStyle,
                        );
                      },
                    ),
                  ),
                  barGroups: [
                    for (final (index, group) in groups.indexed)
                      BarChartGroupData(
                        x: index,
                        barsSpace: 2,
                        barRods: [for (final bar in group.bars) _buildRod(bar, barWidth, gap)],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        if (legend.isNotEmpty) ...[
          const SizedBox(height: 12),
          ChartLegend(entries: legend),
        ],
      ],
    );
  }

  BarChartRodData _buildRod(List<BarSegment> segments, double width, double gap) {
    final visible = segments.where((segment) => segment.duration > Duration.zero).toList();
    if (visible.length == 1) {
      final segment = visible.single;
      return BarChartRodData(
        toY: Statistics.hours(segment.duration),
        color: segment.color,
        width: width,
        borderRadius: const BorderRadius.vertical(top: _barRadius),
      );
    }
    final stackItems = <BarChartRodStackItem>[];
    var y = 0.0;
    for (final segment in visible) {
      final top = y + Statistics.hours(segment.duration);
      stackItems.add(BarChartRodStackItem(y, max(y, top - gap), segment.color));
      y = top;
    }
    return BarChartRodData(
      toY: y,
      color: Colors.transparent,
      width: width,
      rodStackItems: stackItems,
      borderRadius: const BorderRadius.vertical(top: _barRadius),
    );
  }
}

/// Line chart of durations over the buckets in [labels].
class DurationLineChart extends StatelessWidget {
  final List<String> labels;
  final List<LineSeries> series;
  final double height;

  const DurationLineChart({super.key, required this.labels, required this.series, this.height = _chartHeight});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxHours = series.expand((s) => s.values).map(Statistics.hours).fold(0.0, max);
    if (maxHours == 0) return NoStatData(height: height);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final axes = _DurationAxes(theme, labels, constraints.maxWidth);
              return LineChart(
                LineChartData(
                  minY: 0,
                  maxY: maxHours * 1.1,
                  minX: 0,
                  maxX: max(1, labels.length - 1).toDouble(),
                  titlesData: axes.titles,
                  gridData: axes.grid,
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      getTooltipColor: (_) => axes.tooltipColor,
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItems: (spots) => [
                        for (final (index, spot) in spots.indexed)
                          LineTooltipItem(
                            '${index == 0 ? '${labels[spot.x.toInt()]}\n' : ''}'
                                '${series[spot.barIndex].label}: ${formatDuration(series[spot.barIndex].values[spot.x.toInt()])}',
                            axes.tooltipStyle,
                          ),
                      ],
                    ),
                  ),
                  lineBarsData: [
                    for (final s in series)
                      LineChartBarData(
                        spots: [
                          for (final (index, value) in s.values.indexed) FlSpot(index.toDouble(), Statistics.hours(value)),
                        ],
                        color: s.color,
                        barWidth: 2,
                        dashArray: s.dashed ? const [6, 4] : null,
                        dotData: FlDotData(show: labels.length <= 31),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        ChartLegend(entries: [for (final s in series) (color: s.color, label: s.label)]),
      ],
    );
  }
}

/// A slice of a [DurationDonutChart].
typedef DonutSlice = ({Color color, Duration duration, String label});

/// Donut chart of durations showing the total, or the touched slice, in its center.
class DurationDonutChart extends StatefulWidget {
  final List<DonutSlice> slices;
  final String totalLabel;
  final double size;

  const DurationDonutChart({super.key, required this.slices, required this.totalLabel, this.size = _chartHeight});

  @override
  State<DurationDonutChart> createState() => _DurationDonutChartState();
}

class _DurationDonutChartState extends State<DurationDonutChart> {
  int? _touchedIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slices = widget.slices.where((slice) => slice.duration > Duration.zero).toList()
      ..sort((a, b) => b.duration.compareTo(a.duration));
    if (slices.isEmpty) return NoStatData(height: widget.size);

    final total = slices.fold(Duration.zero, (sum, slice) => sum + slice.duration);
    final touched = _touchedIndex != null && _touchedIndex! < slices.length ? slices[_touchedIndex!] : null;
    String percent(Duration duration) => '${(duration.inSeconds * 100 / total.inSeconds).round()} %';
    final ringWidth = widget.size * 0.14;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: widget.size / 2 - ringWidth - 6,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      final index = response?.touchedSection?.touchedSectionIndex;
                      final newIndex = event.isInterestedForInteractions && index != null && index >= 0 ? index : null;
                      if (newIndex != _touchedIndex) setState(() => _touchedIndex = newIndex);
                    },
                  ),
                  sections: [
                    for (final (index, slice) in slices.indexed)
                      PieChartSectionData(
                        value: slice.duration.inSeconds.toDouble(),
                        color: slice.color,
                        radius: index == _touchedIndex ? ringWidth + 6 : ringWidth,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              IgnorePointer(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatDuration(touched?.duration ?? total),
                      style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    SizedBox(
                      width: widget.size * 0.5,
                      child: Text(
                        touched == null ? widget.totalLabel : '${touched.label} · ${percent(touched.duration)}',
                        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ChartLegend(entries: [
          for (final slice in slices)
            (color: slice.color, label: '${slice.label} · ${formatDuration(slice.duration)} (${percent(slice.duration)})'),
        ]),
      ],
    );
  }
}
