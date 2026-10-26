import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';

const double _cellSize = 13;
const double _cellGap = 3;
const int _levels = 4;

/// Calendar grid with one cell per day from [from] (inclusive) to [to] (exclusive).
/// The intensity of [color] shows the duration of each day relative to the longest day.
class ActivityHeatmap extends StatelessWidget {
  final Map<DateTime, Duration> perDay;
  final DateTime from;
  final DateTime to;
  final Color color;

  const ActivityHeatmap({
    super.key,
    required this.perDay,
    required this.from,
    required this.to,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final emptyColor = theme.colorScheme.surfaceContainerHighest;
    final labelStyle = theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final maxDuration = perDay.values.fold(Duration.zero, (a, b) => a > b ? a : b);

    Color colorFor(Duration duration) {
      if (duration <= Duration.zero || maxDuration == Duration.zero) return emptyColor;
      final level = (duration.inSeconds * _levels / maxDuration.inSeconds).ceil().clamp(1, _levels);
      return Color.lerp(emptyColor, color, level / _levels)!;
    }

    final weeks = <DateTime>[
      for (var week = startOfWeek(from); week.isBefore(to); week = addDays(week, 7)) week,
    ];
    final weekdayLabels = {
      DateTime.monday: DateFormat.E().format(DateTime(2024, 1, 1)),
      DateTime.wednesday: DateFormat.E().format(DateTime(2024, 1, 3)),
      DateTime.friday: DateFormat.E().format(DateTime(2024, 1, 5)),
    };

    Widget cell(DateTime day) {
      if (day.isBefore(from) || !day.isBefore(to)) {
        return const SizedBox(width: _cellSize, height: _cellSize);
      }
      final duration = perDay[day] ?? Duration.zero;
      return Tooltip(
        message: '${DateFormat.yMMMEd().format(day)}: ${l10n.hoursShort(formatHoursMinutes(duration))}',
        child: Container(
          width: _cellSize,
          height: _cellSize,
          decoration: BoxDecoration(color: colorFor(duration), borderRadius: BorderRadius.circular(3)),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Weekday labels
            Padding(
              padding: const EdgeInsets.only(top: 16, right: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
                    SizedBox(
                      height: _cellSize + _cellGap,
                      child: Text(weekdayLabels[weekday] ?? '', style: labelStyle),
                    ),
                ],
              ),
            ),
            Expanded(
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
                              child: OverflowBox(
                                maxWidth: 40,
                                alignment: Alignment.topLeft,
                                child: index == 0 || addDays(week, 6).month != addDays(weeks[index - 1], 6).month
                                    ? Text(DateFormat.MMM().format(addDays(week, 6)), style: labelStyle)
                                    : null,
                              ),
                            ),
                            for (var offset = 0; offset < 7; offset++)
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
