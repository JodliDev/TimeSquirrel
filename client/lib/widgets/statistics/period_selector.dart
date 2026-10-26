import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/gen_l10n/app_localizations.dart';
import '../../providers/projects_provider.dart';
import '../../statistics/statistics_period.dart';
import '../project_dropdown_form_field.dart';

/// Controls to select the [StatisticsPeriod] and, if [onProjectChanged] is set, the project filter.
class StatisticsFilterBar extends ConsumerWidget {
  final StatisticsPeriod period;
  final ValueChanged<StatisticsPeriod> onPeriodChanged;
  final int? projectId;
  final ValueChanged<int?>? onProjectChanged;

  const StatisticsFilterBar({
    super.key,
    required this.period,
    required this.onPeriodChanged,
    this.projectId,
    this.onProjectChanged,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: period.dateRange,
    );
    if (range != null) {
      onPeriodChanged(StatisticsPeriod.custom(range));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projects = ref.watch(allProjectsProvider).asData?.value ?? const [];

    return Wrap(
      spacing: 12,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SegmentedButton<PeriodType>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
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
              onPeriodChanged(StatisticsPeriod.containing(selected.first, DateTime.now()));
            }
          },
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              tooltip: l10n.previousPeriod,
              onPressed: () => onPeriodChanged(period.shift(-1)),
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
              tooltip: l10n.nextPeriod,
              onPressed: () => onPeriodChanged(period.shift(1)),
            ),
            if (!period.contains(DateTime.now()))
              IconButton(
                icon: const Icon(Icons.today),
                tooltip: l10n.jumpToToday,
                onPressed: () => onPeriodChanged(StatisticsPeriod.containing(
                  period.type == PeriodType.custom ? PeriodType.week : period.type,
                  DateTime.now(),
                )),
              ),
          ],
        ),
        if (onProjectChanged != null)
          SizedBox(
            width: 220,
            child: DropdownButtonFormField<int?>(
              initialValue: projectId,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.project, isDense: true),
              items: [
                ProjectDropdownEntry(value: null, label: l10n.allProjects, color: Colors.transparent),
                for (final project in projects)
                  ProjectDropdownEntry(value: project.id, label: project.name, color: project.color),
              ],
              onChanged: onProjectChanged,
            ),
          ),
      ],
    );
  }
}
