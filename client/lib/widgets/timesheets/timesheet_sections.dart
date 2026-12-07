import 'package:material_ui/material_ui.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../timesheets/timesheet.dart';
import '../../timesheets/timesheet_tables.dart';
import '../statistics/stat_container.dart';
import '../statistics/stat_table.dart';

/// Tracked and billed time, earnings and the effective rate of [total].
List<StatTile> timesheetTiles(AppLocalizations l10n, Timesheet timesheet, String currency) {
  final total = timesheet.total;
  return [
    StatTile(label: l10n.tracked, value: formatHours(l10n, total.duration), icon: Icons.timer_outlined),
    if (!timesheet.rounding.isNone)
      StatTile(label: l10n.billed, value: formatHours(l10n, total.billedDuration), icon: Icons.receipt_long_outlined),
    StatTile(label: l10n.earned, value: formatAmount(total.amount, currency), icon: Icons.payments_outlined),
    StatTile(
      label: l10n.effectiveRate,
      value: total.effectiveRate == null ? '–' : l10n.ratePerHour(formatRate(total.effectiveRate, currency)),
      description: l10n.effectiveRateDescription,
      icon: Icons.speed,
      width: 200,
    ),
    StatTile(
      label: l10n.paidTime,
      value: formatPercent(total.paidShare),
      description: l10n.paidTimeDescription,
      icon: Icons.pie_chart_outline,
    ),
  ];
}

/// A [TimesheetTable] in a card. [subtitle] replaces the subtitle of the table.
class TimesheetTableCard extends StatelessWidget {
  final TimesheetTable table;
  final String? subtitle;

  const TimesheetTableCard({super.key, required this.table, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return StatCard(
      title: table.title,
      subtitle: subtitle ?? table.subtitle,
      child: table.rows.isEmpty
          ? const NoStatData()
          : StatTable(columns: table.columns, rows: table.rows, footer: table.footer),
    );
  }
}

String roundingMethodName(AppLocalizations l10n, RoundingMethod method) => switch (method) {
  RoundingMethod.nearest => l10n.roundNearest,
  RoundingMethod.up => l10n.roundUp,
  RoundingMethod.down => l10n.roundDown,
};

/// Dropdowns selecting the [Rounding] of the durations.
class RoundingSelector extends StatelessWidget {
  final Rounding rounding;
  final ValueChanged<Rounding> onChanged;

  const RoundingSelector({super.key, required this.rounding, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        DropdownMenu<int>(
          key: const ValueKey('roundingStep'),
          initialSelection: rounding.minutes,
          selectOnly: true,
          label: Text(l10n.rounding),
          leadingIcon: const Icon(Icons.timelapse, size: 18),
          dropdownMenuEntries: [
            for (final minutes in Rounding.steps)
              DropdownMenuEntry(value: minutes, label: minutes == 0 ? l10n.noRounding : l10n.minutesShort(minutes)),
          ],
          onSelected: (minutes) => onChanged(Rounding(minutes ?? 0, rounding.method)),
        ),
        if (!rounding.isNone)
          DropdownMenu<RoundingMethod>(
            key: const ValueKey('roundingMethod'),
            initialSelection: rounding.method,
            selectOnly: true,
            label: Text(l10n.roundingMethod),
            dropdownMenuEntries: [
              for (final method in RoundingMethod.values)
                DropdownMenuEntry(value: method, label: roundingMethodName(l10n, method)),
            ],
            onSelected: (method) => onChanged(Rounding(rounding.minutes, method ?? rounding.method)),
          ),
      ],
    );
  }
}
