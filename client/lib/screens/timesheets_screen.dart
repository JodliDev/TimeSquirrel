import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/timesheet_provider.dart';
import '../timesheets/timesheet.dart';
import '../timesheets/timesheet_csv.dart';
import '../timesheets/timesheet_pdf.dart';
import '../timesheets/timesheet_tables.dart';
import '../widgets/project_autocomplete_form_field.dart';
import '../widgets/error_dialog.dart';
import '../widgets/statistics/period_selector.dart';
import '../widgets/statistics/stat_container.dart';
import '../widgets/timesheets/timesheet_sections.dart';

enum _TimesheetTab { hours, earnings, entries, rates }

/// Timesheets of the tracked hours and earnings, e.g. for invoices.
class TimesheetsScreen extends ConsumerStatefulWidget {
  const TimesheetsScreen({super.key});

  @override
  ConsumerState<TimesheetsScreen> createState() => _TimesheetsScreenState();
}

class _TimesheetsScreenState extends ConsumerState<TimesheetsScreen> with SingleTickerProviderStateMixin, SelectedPeriodState<TimesheetsScreen> {
  late final TabController _tabController = TabController(length: _TimesheetTab.values.length, vsync: this);
  String? _projectHashId;

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  _TimesheetTab get _currentTab => _TimesheetTab.values[_tabController.index];

  /// The tables shown on [tab].
  List<TimesheetTable> _tables(
    _TimesheetTab tab,
    AppLocalizations l10n,
    Timesheet timesheet,
    Map<String, Project> projects,
    String currency,
  ) {
    final buckets = selectedPeriod.timesheetBuckets(l10n, firstDayOfWeekOf(context));
    return switch (tab) {
      _TimesheetTab.hours => [hoursTable(l10n, timesheet.matrix(buckets), projects)],
      _TimesheetTab.earnings => [earningsTable(l10n, timesheet.matrix(buckets), projects, currency)],
      _TimesheetTab.entries => entriesTables(l10n, timesheet, projects, currency),
      _TimesheetTab.rates => [ratesTable(l10n, timesheet, projects, currency)],
    };
  }

  /// The table of the current tab as CSV.
  String _buildCsv(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) {
    final buckets = selectedPeriod.timesheetBuckets(l10n, firstDayOfWeekOf(context));
    return toCsv(switch (_currentTab) {
      _TimesheetTab.hours => hoursCsv(l10n, timesheet.matrix(buckets), projects),
      _TimesheetTab.earnings => earningsCsv(l10n, timesheet.matrix(buckets), projects),
      _TimesheetTab.entries => entriesCsv(l10n, timesheet, projects, currency),
      _TimesheetTab.rates => ratesCsv(l10n, timesheet, projects, currency),
    });
  }

  /// The tables of the current tab as PDF, with the period, project filter, rounding and key figures.
  Future<Uint8List> _buildPdf(AppLocalizations l10n, Timesheet timesheet, Map<String, Project> projects, String currency) async {
    final total = timesheet.total;
    final rounding = timesheet.rounding;
    return buildTimesheetPdf(
      l10n: l10n,
      fonts: await loadPdfFonts(),
      title: l10n.timesheet,
      details: [
        selectedPeriod.label(),
        _projectHashId == null ? l10n.allProjects : projects[_projectHashId]?.name ?? '',
        if (!rounding.isNone) l10n.roundedTo(roundingMethodName(l10n, rounding.method), rounding.minutes),
      ],
      summary: [
        (l10n.tracked, formatHours(l10n, total.duration)),
        if (!rounding.isNone) (l10n.billed, formatHours(l10n, total.billedDuration)),
        (l10n.earned, formatAmount(total.amount, currency)),
        if (total.effectiveRate != null) (l10n.effectiveRate, l10n.ratePerHour(formatRate(total.effectiveRate, currency))),
      ],
      tables: _tables(_currentTab, l10n, timesheet, projects, currency),
    );
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  /// Lets the user choose where to save the export of the current tab, built by [buildBytes].
  Future<void> _export(
    AppLocalizations l10n, {
    required String dialogTitle,
    required String extension,
    required String mimeType,
    required Future<Uint8List> Function() buildBytes,
  }) async {
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: dialogTitle,
        fileName: timesheetFileName(_currentTab.name, selectedPeriod.from, selectedPeriod.to, extension),
        bytes: await buildBytes(),
        mimeType: mimeType,
        allowedExtensions: [extension],
      );
      // Null if the user canceled the dialog
      if (uri != null) _showMessage(l10n.timesheetSaved);
    } catch (error) {
      if (mounted) showErrorDialog(context, l10n.errorPrefix(errorMessage(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final projects = ref.watch(allProjectsMapProvider).asData?.value ?? {};
    final currency = currencySymbol(ref.watch(currencyProvider).value);
    final rounding = ref.watch(roundingProvider).value;
    final timesheetAsync = rounding == null
        ? const AsyncLoading<Timesheet>()
        : ref.watch(timesheetProvider((from: selectedPeriod.from, to: selectedPeriod.to, projectHashId: _projectHashId, rounding: rounding)));
    final timesheet = timesheetAsync.asData?.value;

    Widget tabView(List<Widget> children) => ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index > 0) const SizedBox(height: 12),
          child,
        ],
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.timesheets),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.hours),
            Tab(text: l10n.earnings),
            Tab(text: l10n.entries),
            Tab(text: l10n.rates),
          ],
        ),
        actions: [
          ProjectAutocompleteFormField(
            width: 220,
            value: _projectHashId,
            tiny: true,
            onChanged: (project) => setState(() => _projectHashId = project.syncIdHash),
            onAllSelected: () => setState(() => _projectHashId = null),
          ),
          MenuAnchor(
            menuChildren: [
              MenuItemButton(
                leadingIcon: const Icon(Icons.table_view_outlined),
                onPressed: () => _export(
                  l10n,
                  dialogTitle: l10n.exportToCsv,
                  extension: 'csv',
                  mimeType: 'text/csv',
                  buildBytes: () async => csvBytes(_buildCsv(l10n, timesheet!, projects, currency)),
                ),
                child: Text(l10n.exportToCsv),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.picture_as_pdf_outlined),
                onPressed: () => _export(
                  l10n,
                  dialogTitle: l10n.exportToPdf,
                  extension: 'pdf',
                  mimeType: 'application/pdf',
                  buildBytes: () => _buildPdf(l10n, timesheet!, projects, currency),
                ),
                child: Text(l10n.exportToPdf),
              ),
            ],
            builder: (context, controller, _) => IconButton(
              icon: const Icon(Icons.file_download_outlined),
              tooltip: l10n.exportTimesheet,
              onPressed: timesheet == null ? null : () => controller.isOpen ? controller.close() : controller.open(),
            ),
          ),
        ],
      ),
      drawer: const CategoriesDrawer(),
      // The period selector scrolls away with the content to leave room on small screens
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: PeriodSelector(
              period: selectedPeriod,
              onChanged: (period) => setState(() => selectedPeriod = period),
              trailing: [
                if (rounding != null)
                  RoundingSelector(rounding: rounding, onChanged: (value) => ref.read(roundingProvider.notifier).set(value)),
              ],
            ),
          ),
        ],
        body: timesheetAsync.when(
          data: (timesheet) {
            final tiles = StatTileRow(tiles: timesheetTiles(l10n, timesheet, currency));
            return TabBarView(
              controller: _tabController,
              children: [
                for (final tab in _TimesheetTab.values)
                  tabView([
                    tiles,
                    for (final table in _tables(tab, l10n, timesheet, projects, currency))
                      TimesheetTableCard(
                        table: table,
                        // The matrices show the period, the other tables their own subtitle
                        subtitle: tab == _TimesheetTab.hours || tab == _TimesheetTab.earnings ? selectedPeriod.label() : null,
                      ),
                    if (tab == _TimesheetTab.entries && timesheet.entries.isEmpty) const NoStatData(),
                  ]),
              ],
            );
          },
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, stack) => Center(child: Text(l10n.errorPrefix(err.toString()))),
        ),
      ),
    );
  }
}
