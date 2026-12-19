import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:time_squirrel_client/widgets/pro_feature.dart';

import '../constants.dart';
import '../database/database.dart';
import '../drawer.dart';
import '../floating_notification/desktop/desktop_windows.dart';
import '../l10n/first_day_of_week_localizations.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/close_to_tray_provider.dart';
import '../providers/show_recording_floating_notification_provider.dart';
import '../providers/first_day_of_week_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/timesheet_provider.dart';
import '../widgets/pro_status_card.dart';
import 'server_sync_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isSyncing = false;
  bool _isInitialized = false;
  SyncState? _syncState;

  @override
  void initState() {
    super.initState();
    _loadSyncState();
  }

  Future<void> _loadSyncState() async {
    final state = await ref.read(syncServiceProvider).getSyncState();
    if (mounted) {
      setState(() {
        _syncState = state;
        _isInitialized = true;
      });
    }
  }

  bool get _hasCredentials => _syncState?.hasCredentials ?? false;

  Future<void> _setEnabled(bool enabled) async {
    await ref.read(syncServiceProvider).setEnabled(enabled);
    await _loadSyncState();
  }

  Future<void> _syncNow() async {
    setState(() => _isSyncing = true);
    await ref.read(syncServiceProvider).sync();
    await _loadSyncState();

    if (mounted) {
      setState(() => _isSyncing = false);
    }
  }

  String _syncStatus(AppLocalizations l10n) {
    final state = _syncState;
    if (state == null || !state.enabled) {
      return l10n.syncNotEnabled;
    }
    return state.cloudSync ? l10n.cloudSync : l10n.serverSyncWithUrl(state.url);
  }

  Widget _buildSyncCard(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final enabled = _syncState?.enabled ?? false;
    final lastSync = _syncState?.lastSync;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.sync, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  enabled ? (_syncState!.cloudSync ? Icons.cloud_done : Icons.dns) : Icons.cloud_off_outlined,
                  color: enabled ? Colors.green : theme.hintColor,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(_syncStatus(l10n), style: theme.textTheme.titleMedium)),
              ],
            ),
            if (_hasCredentials) ...[
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.enableServerSync),
                value: enabled,
                onChanged: _setEnabled,
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      l10n.lastSync(
                        lastSync != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(lastSync.toLocal()) : l10n.never,
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        FilledButton.icon(
                          onPressed: !enabled || _isSyncing ? null : _syncNow,
                          icon: _isSyncing
                              ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                              : const Icon(Icons.sync),
                          label: Text(l10n.syncNow),
                        ),
                        FilledButton.icon(
                          onPressed: () async {
                            await context.push(ServerSyncScreen.path);
                            _loadSyncState();
                          },
                          icon: const Icon(Icons.settings_outlined),
                          label: Text(l10n.setUpSync),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ]
            else ...[
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentGeometry.center,
                child: FilledButton.icon(
                  onPressed: () async {
                    await context.push(ServerSyncScreen.path);
                    _loadSyncState();
                  },
                  icon: const Icon(Icons.settings_outlined),
                  label: Text(l10n.setUpSync),
                ),
              ),
            ]
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settings),
      ),
      drawer: const CategoriesDrawer(),
      body: !_isInitialized
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const ProStatusCard(),
                  const SizedBox(height: 16),
                  _buildSyncCard(context),
                  const SizedBox(height: 16),
                  const _GeneralSettingsCard(),
                  const SizedBox(height: 16),
                  const _AboutCard(),
                ],
              ),
            ),
    );
  }
}

/// Settings of the timesheets
class _GeneralSettingsCard extends ConsumerStatefulWidget {
  const _GeneralSettingsCard();

  @override
  ConsumerState<_GeneralSettingsCard> createState() => _GeneralSettingsCardState();
}

class _GeneralSettingsCardState extends ConsumerState<_GeneralSettingsCard> {
  /// Value of the option to use the first day of the week of the region, because [DropdownButton] shows no item for null
  static const _regionDefault = 0;

  final _controller = TextEditingController();
  bool _loaded = false;

  Widget _buildFirstDayOfWeekField(BuildContext context, AppLocalizations l10n, AsyncValue<int?> firstDayOfWeek) {
    final weekdayFormat = DateFormat.EEEE(Localizations.localeOf(context).toString());
    // A Monday, to get the names of the weekdays
    final monday = DateTime(2024, 1, 1);
    String weekdayName(int weekday) => weekdayFormat.format(addDays(monday, weekday - DateTime.monday));

    return DropdownButtonFormField<int>(
      // Recreated once the saved value is loaded, because initialValue is only read once
      key: ValueKey(firstDayOfWeek.value),
      initialValue: firstDayOfWeek.value ?? _regionDefault,
      decoration: InputDecoration(
        labelText: l10n.firstDayOfWeek,
        helperText: l10n.firstDayOfWeekDescription,
        prefixIcon: const Icon(Icons.calendar_view_week),
      ),
      items: [
        DropdownMenuItem(
          value: _regionDefault,
          child: Text(l10n.firstDayOfWeekRegionDefault(weekdayName(localeFirstDayOfWeekOf(context)))),
        ),
        for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++)
          DropdownMenuItem(value: weekday, child: Text(weekdayName(weekday))),
      ],
      onChanged: !firstDayOfWeek.hasValue
          ? null
          : (value) => ref.read(firstDayOfWeekProvider.notifier).set(value == _regionDefault ? null : value),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currency = ref.watch(currencyProvider);
    final closeToTray = ref.watch(closeToTrayProvider).value;
    final showRecordingFloatingNotification = ref.watch(showRecordingFloatingNotificationProvider).value;
    final firstDayOfWeek = ref.watch(firstDayOfWeekProvider);
    if (!_loaded && currency.hasValue) {
      _loaded = true;
      _controller.text = currency.value ?? '';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.general, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              enabled: _loaded,
              maxLength: 5,
              decoration: InputDecoration(
                labelText: l10n.currencySymbol,
                hintText: defaultCurrencySymbol,
                helperText: l10n.currencySymbolDescription,
                prefixIcon: const Icon(Icons.currency_exchange),
                counterText: '',
              ),
              onChanged: (value) => ref.read(currencyProvider.notifier).set(value),
            ),
            const SizedBox(height: 32),
            _buildFirstDayOfWeekField(context, l10n, firstDayOfWeek),
            if (usesDesktopWindows) ...[
              const SizedBox(height: 32),
              ProFeature(
                iconAlignment: IconAlignment.end,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.closeToTray),
                  subtitle: Text(l10n.closeToTrayDescription),
                  value: closeToTray ?? false,
                  onChanged: closeToTray == null ? null : (value) => ref.read(closeToTrayProvider.notifier).set(value),
                ),
              ),
            ],
            const SizedBox(height: 32),
            ProFeature(
              iconAlignment: IconAlignment.end,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.showRecordingFloatingNotification),
                subtitle: Text(l10n.showRecordingFloatingNotificationDescription),
                value: showRecordingFloatingNotification ?? false,
                onChanged: showRecordingFloatingNotification == null
                    ? null
                    : (value) => ref.read(showRecordingFloatingNotificationProvider.notifier).set(value),
                ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the current version of the app, a link to its source code and a button to report a problem
class _AboutCard extends StatelessWidget {
  const _AboutCard();

  /// [PackageInfo.fromPlatform] caches the info, but a new future would still show the placeholder for a frame
  static final Future<PackageInfo> _packageInfo = PackageInfo.fromPlatform();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.about, style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            FutureBuilder<PackageInfo>(
              future: _packageInfo,
              builder: (context, snapshot) {
                final info = snapshot.data;
                final version = info == null
                    ? '…'
                    : (info.buildNumber.isEmpty ? info.version : '${info.version}+${info.buildNumber}');
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline),
                  title: Text(l10n.appVersion),
                  subtitle: Text(snapshot.hasError ? '-' : version),
                );
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.code),
              title: Text(l10n.sourceCode),
              subtitle: Text(
                sourceCodeUrl,
                style: TextStyle(color: theme.colorScheme.primary, decoration: TextDecoration.underline),
              ),
              onTap: () => launchUrl(Uri.parse(sourceCodeUrl), mode: LaunchMode.externalApplication),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.bug_report_outlined),
              label: Text(l10n.reportProblem),
              onPressed: () => launchUrl(Uri.parse(reportIssueUrl), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
      ),
    );
  }
}
