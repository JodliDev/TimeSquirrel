import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../methods.dart';
import '../../statistics/statistics_period.dart';
import '../pro_feature.dart';

/// Keeps the [selectedPeriod] of a screen, which starts as the current week.
/// Weeks start with the first day of the week of the locale, and follow it when the locale changes.
mixin SelectedPeriodState<T extends StatefulWidget> on State<T> {
  late StatisticsPeriod selectedPeriod;

  /// The first day of the week [selectedPeriod] was created for. Null until the locale is available
  int? _firstDayOfWeek;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The locale is not available in initState
    final firstDayOfWeek = firstDayOfWeekOf(context);
    if (firstDayOfWeek != _firstDayOfWeek) {
      selectedPeriod = _firstDayOfWeek == null
          ? StatisticsPeriod.containing(PeriodType.week, clock.now(), firstDayOfWeek)
          : selectedPeriod.withFirstDayOfWeek(firstDayOfWeek);
      _firstDayOfWeek = firstDayOfWeek;
    }
  }
}

/// Selects the type of a [StatisticsPeriod] (week, month, year or a custom range) and moves it back and forth.
/// [trailing] widgets are shown in the same row, e.g. further options of the screen.
class PeriodSelector extends StatelessWidget {
  final StatisticsPeriod period;
  final ValueChanged<StatisticsPeriod> onChanged;
  final List<Widget> trailing;

  const PeriodSelector({super.key, required this.period, required this.onChanged, this.trailing = const []});

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: period.dateRange,
    );
    if (range != null) {
      onChanged(StatisticsPeriod.custom(range));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: ProFeature(
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SegmentedButton<PeriodType>(
              showSelectedIcon: false,
              // Match the height of the DropdownMenu (56 + density adjustment).
              // Height is controlled via padding because SegmentedButton ignores minimumSize.
              style: SegmentedButton.styleFrom(
                padding: EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 18 - theme.visualDensity.baseSizeAdjustment.dy / 2,
                ),
              ),
              segments: [
                ButtonSegment(value: PeriodType.week, label: Text(l10n.week)),
                ButtonSegment(value: PeriodType.month, label: Text(l10n.month)),
                ButtonSegment(value: PeriodType.year, label: Text(l10n.year)),
                ButtonSegment(value: PeriodType.custom, label: Text(l10n.custom)),
              ],
              selected: {period.type},
              onSelectionChanged: (selected) {
                if (selected.first == PeriodType.custom) {
                  _pickCustomRange(context);
                } else {
                  onChanged(StatisticsPeriod.containing(selected.first, clock.now(), firstDayOfWeekOf(context)));
                }
              },
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => onChanged(period.shift(-1)),
                ),
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: period.type == PeriodType.custom ? () => _pickCustomRange(context) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: Text(period.label(), style: theme.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => onChanged(period.shift(1)),
                ),
                if (!period.contains(clock.now()))
                  IconButton(
                    icon: const Icon(Icons.today),
                    tooltip: l10n.jumpToToday,
                    onPressed: () => onChanged(StatisticsPeriod.containing(
                      period.type == PeriodType.custom ? PeriodType.week : period.type,
                      clock.now(),
                      firstDayOfWeekOf(context),
                    )),
                  ),
              ],
            ),
            ...trailing,
          ],
        ),
      ),
    );
  }
}
