import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/auth_provider.dart';
import '../providers/sync_service_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _urlController = TextEditingController();
  bool _enabled = false;
  DateTime? _lastSync;
  bool _isLoading = false;
  bool _isSyncing = false;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _loadSyncState();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _loadSyncState() async {
    final syncService = ref.read(syncServiceProvider);
    final state = await syncService.getPrimarySyncState();
    if (mounted) {
      setState(() {
        if (state != null) {
          _urlController.text = state.url;
          _enabled = state.enabled;
          _lastSync = state.lastSync;
        }
        _isInitialized = true;
      });
    }
  }

  Future<void> _saveSettings() async {
    setState(() => _isLoading = true);
    final syncService = ref.read(syncServiceProvider);
    await syncService.saveSyncState(
      url: _urlController.text.trim(),
      enabled: _enabled,
      lastSync: _lastSync,
    );
    if (mounted) {
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.save)),
      );
    }
  }

  Future<void> _syncNow() async {
    setState(() => _isSyncing = true);
    final syncService = ref.read(syncServiceProvider);

    // Save state first before syncing to make sure current input is used
    await syncService.saveSyncState(
      url: _urlController.text.trim(),
      enabled: _enabled,
      lastSync: _lastSync,
    );

    final result = await syncService.sync();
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final authState = ref.watch(authProvider);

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
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.serverSync,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          TextFormField(
                            controller: _urlController,
                            decoration: InputDecoration(
                              labelText: l10n.serverUrl,
                              hintText: 'http://localhost:3000',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.cloud_outlined),
                            ),
                          ),
                          const SizedBox(height: 16),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(l10n.enableServerSync),
                            value: _enabled,
                            onChanged: (val) {
                              setState(() => _enabled = val);
                              _saveSettings();
                            },
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _lastSync != null
                                ? l10n.lastSync(
                                    DateFormat('yyyy-MM-dd HH:mm:ss').format(_lastSync!.toLocal()),
                                  )
                                : l10n.lastSync(l10n.never),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: Theme.of(context).hintColor,
                                ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: _isLoading ? null : _saveSettings,
                                  icon: const Icon(Icons.save_outlined),
                                  label: Text(l10n.save),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: !_enabled || _isSyncing ? null : _syncNow,
                                  icon: _isSyncing
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      : const Icon(Icons.sync),
                                  label: Text(l10n.syncNow),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.account,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 16),
                          if (authState.isAuthenticated) ...[
                            Text(
                              'User ID: ${authState.userId}',
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () async {
                                await ref.read(authProvider.notifier).logout();
                              },
                              icon: const Icon(Icons.logout),
                              label: Text(l10n.logout),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                                foregroundColor: Theme.of(context).colorScheme.onErrorContainer,
                              ),
                            ),
                          ] else ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => context.push('/login'),
                                    icon: const Icon(Icons.login),
                                    label: Text(l10n.login),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: () => context.push('/register'),
                                    icon: const Icon(Icons.person_add_outlined),
                                    label: Text(l10n.register),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
