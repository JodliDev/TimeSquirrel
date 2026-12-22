import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../constants.dart';
import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';

const double _cellSize = 13;
const double _cellGap = 3;
const int _levels = 4;

/// Calendar grid with one cell per day from [from] (inclusive) to [to] (exclusive).
/// The intensity of [color] shows the duration of each day relative to the longest day.
/// If [colorPerDay] is set, its color is used for the days it contains instead of [color].
class ActivityHeatmap extends StatelessWidget {
  final Map<DateTime, Duration> perDay;
  final DateTime from;
  final DateTime to;
  final Color color;
  final Map<DateTime, Color>? colorPerDay;

  const ActivityHeatmap({
    super.key,
    required this.perDay,
    required this.from,
    required this.to,
    required this.color,
    this.colorPerDay,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final emptyColor = theme.colorScheme.surfaceContainerHighest;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final maxDuration = perDay.values.fold(Duration.zero, (a, b) => a > b ? a : b);

    Color colorFor(DateTime day, Duration duration) {
      if (duration <= Duration.zero || maxDuration == Duration.zero) return emptyColor;
      final level = (duration.inSeconds * _levels / maxDuration.inSeconds).ceil().clamp(1, _levels);
      return Color.lerp(emptyColor, colorPerDay?[day] ?? color, level / _levels)!;
    }

    final firstDayOfWeek = firstDayOfWeekOf(context);
    final weeks = <DateTime>[
      for (var week = startOfWeek(from, firstDayOfWeek); week.isBefore(to); week = addDays(week, weekLength)) week,
    ];
    final weekdayLabels = DateFormat().dateSymbols.SHORTWEEKDAYS;

    bool hasMonthLabel(int index) {
      if (index == 0) {
        // A month with only one column has no space for its label when the next month follows directly
        return weeks.length == 1 || weeks[1].month == weeks[0].month;
      }
      return weeks[index].month != weeks[index - 1].month;
    }

    Widget cell(DateTime day) {
      if (day.isBefore(from) || !day.isBefore(to)) {
        return const SizedBox(width: _cellSize, height: _cellSize);
      }
      final duration = perDay[day] ?? Duration.zero;
      return Tooltip(
        message: '${DateFormat.yMMMEd().format(day)}: ${l10n.hoursShort(formatDuration(duration))}',
        child: Container(
          width: _cellSize,
          height: _cellSize,
          decoration: BoxDecoration(color: colorFor(day, duration), borderRadius: BorderRadius.circular(3)),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Weekday labels
            Padding(
              padding: const EdgeInsets.only(top: 16, right: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var offset = 0; offset < weekLength; ++offset)
                    SizedBox(
                      height: _cellSize + _cellGap,
                      child: Text(weekdayLabels[(offset + firstDayOfWeek) % weekLength], style: labelStyle),
                    ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                // Starts at the end, so the latest weeks are visible
                reverse: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, week) in weeks.indexed)
                      Padding(
                        padding: const EdgeInsets.only(right: _cellGap),
                        child: Column(
                          children: [
                            // Month label above the first week of each month
                            SizedBox(
                              height: 16,
                              width: _cellSize,
                              child: hasMonthLabel(index)
                                  ? OverflowBox(
                                    maxWidth: 40,
                                    alignment: Alignment.topLeft,
                                    child: Text(DateFormat.MMM().format(week), style: labelStyle),
                                  )
                                  : null,
                            ),
                            for (var offset = 0; offset < weekLength; offset++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: _cellGap),
                                child: cell(addDays(week, offset)),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(l10n.less, style: labelStyle),
            for (var level = 0; level <= _levels; level++)
              Container(
                width: _cellSize,
                height: _cellSize,
                margin: const EdgeInsets.symmetric(horizontal: _cellGap / 2),
                decoration: BoxDecoration(
                  color: Color.lerp(emptyColor, color, level / _levels),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            Text(l10n.more, style: labelStyle),
          ],
        ),
      ],
    );
  }
}
