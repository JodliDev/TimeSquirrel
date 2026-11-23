import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:time_squirrel_client/widgets/premium_feature.dart';

import '../database/database.dart';
import '../drawer.dart';
import '../floating_notification/desktop/desktop_windows.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/close_to_tray_provider.dart';
import '../providers/sync_service_provider.dart';
import '../widgets/add_device_card.dart';
import '../widgets/connected_devices_card.dart';
import '../widgets/caldav_settings_card.dart';
import '../widgets/premium_status_card.dart';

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

  bool get _hasServerSync => _hasCredentials && _syncState!.url.trim().isNotEmpty;

  Future<void> _setEnabled(bool enabled) async {
    final state = _syncState!;
    await ref.read(syncServiceProvider).saveSyncState(
          url: state.url,
          cloudSync: state.cloudSync,
          enabled: enabled,
          lastSync: state.lastSync,
          userId: state.userId,
          token: state.token,
        );
    await _loadSyncState();
  }

  Future<void> _syncNow() async {
    setState(() => _isSyncing = true);
    final result = await ref.read(syncServiceProvider).sync();
    await _loadSyncState();

    if (mounted) {
      setState(() => _isSyncing = false);
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.success
                ? (result.message ?? l10n.syncSuccess)
                : (result.message ?? l10n.syncFailed),
          ),
          backgroundColor: result.success ? Colors.green : Colors.red,
        ),
      );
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
                  enabled ? (_syncState!.cloudSync ? Icons.cloud_done_outlined : Icons.dns_outlined) : Icons.cloud_off_outlined,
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
                  Text(
                    l10n.lastSync(
                      lastSync != null ? DateFormat('yyyy-MM-dd HH:mm:ss').format(lastSync.toLocal()) : l10n.never,
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                  ),
                  const SizedBox(width: 12),
                  IntrinsicWidth(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        ElevatedButton.icon(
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
                        ElevatedButton.icon(
                          onPressed: () async {
                            await context.push('/serverSync');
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
                child: ElevatedButton.icon(
                  onPressed: () async {
                    await context.push('/serverSync');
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
                  const PremiumStatusCard(),
                  const SizedBox(height: 16),
                  _buildSyncCard(context),
                  if (_hasServerSync) ...[
                    const SizedBox(height: 16),
                    AddDeviceCard(syncState: _syncState!),
                    const SizedBox(height: 16),
                    ConnectedDevicesCard(syncState: _syncState!),
                    const SizedBox(height: 16),
                    PremiumFeature(child: CalDavSettingsCard(syncState: _syncState!)),
                  ],
                  if (usesDesktopWindows) ...[
                    const SizedBox(height: 16),
                    PremiumFeature(child: const _WindowSettingsCard()),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Settings of the windows on desktop platforms
class _WindowSettingsCard extends ConsumerWidget {
  const _WindowSettingsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final closeToTray = ref.watch(closeToTrayProvider).value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.windowSettings, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.closeToTray),
              subtitle: Text(l10n.closeToTrayDescription),
              value: closeToTray ?? false,
              onChanged: closeToTray == null ? null : (value) => ref.read(closeToTrayProvider.notifier).set(value),
            ),
          ],
        ),
      ),
    );
  }
}
