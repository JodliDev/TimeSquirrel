import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/widgets/join_code_dialog.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/server_services_provider.dart';
import '../services/session_service.dart';

/// Lists the devices that are connected to the account of [syncState] and lets the user remove other devices
class ConnectedDevicesCard extends ConsumerStatefulWidget {
  final SyncState syncState;

  const ConnectedDevicesCard({super.key, required this.syncState});

  @override
  ConsumerState<ConnectedDevicesCard> createState() => _ConnectedDevicesCardState();
}

class _ConnectedDevicesCardState extends ConsumerState<ConnectedDevicesCard> {
  List<DeviceSession>? _sessions;
  String? _error;
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  @override
  void didUpdateWidget(ConnectedDevicesCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncState.url != widget.syncState.url ||
        oldWidget.syncState.userId != widget.syncState.userId ||
        oldWidget.syncState.token != widget.syncState.token) {
      _loadSessions();
    }
  }

  Future<void> _runRequest(Future<void> Function() request) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await request();
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _loadSessions() => _runRequest(() async {
        final sessions = await ref.read(sessionServiceProvider).getDeviceSessions(widget.syncState);
        if (mounted) setState(() => _sessions = sessions);
      });

  Future<void> _removeSession(DeviceSession session, String name) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.removeDevice),
          content: Text(l10n.removeDeviceConfirmation(name)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.delete, style: const TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
    if (confirmed != true) return;

    await _runRequest(() async {
      await ref.read(sessionServiceProvider).deleteDeviceSession(widget.syncState, session.sessionId);
      if (mounted) {
        setState(() => _sessions = _sessions?.where((s) => s.sessionId != session.sessionId).toList());
      }
    });
  }

  Future<void> _addDevice() async {
    final joinCode = await showDialog<String>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return JoinCodeDialog(
          title: l10n.addDevice,
          confirmLabel: l10n.add,
          description: l10n.addDeviceInstructions,
        );
      },
    );
    if (joinCode == null) {
      return;
    }

    final accountService = ref.read(accountServiceProvider);
    final newDescription = await _request(() => accountService.searchDevice(widget.syncState, joinCode));
    // A claimed but unconfirmed request can not be used by anyone else and expires
    if (newDescription == null || !mounted || !await _confirmNewDevice(newDescription)) {
      return;
    }
    final approved = await _request(() async {
      await accountService.approveDevice(widget.syncState, joinCode);
      return true;
    });
    if (approved == true && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.addDeviceSuccess)));
    }
  }

  /// Runs [request] while showing the busy state. Returns null and shows the error if [request] fails.
  Future<T?> _request<T>(Future<T> Function() request) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      return await request();
    } catch (e) {
      if (mounted) {
        setState(() => _error = errorMessage(e));
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<bool> _confirmNewDevice(String newDescription) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.addDevice),
          content: Text(l10n.addDeviceConfirmation(newDescription)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.deny)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.allow)),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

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
            Row(
              children: [
                Expanded(child: Text(l10n.connectedDevices, style: theme.textTheme.titleLarge)),
                if (_isBusy) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.connectedDevicesDescription,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 8),
            for (final session in _sessions ?? <DeviceSession>[])
              Builder(builder: (context) {
                final name = session.description.isNotEmpty ? session.description : l10n.unknownDevice;
                final lastSync = session.lastSync;
                return ListTile(
                  key: ValueKey(session.sessionId),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(session.isCurrent ? Icons.smartphone : Icons.devices_other),
                  title: Text(session.isCurrent ? '$name (${l10n.thisDevice})' : name),
                  subtitle: Text(
                    l10n.lastSync(
                        lastSync != null ? DateFormat('yyyy-MM-dd HH:mm').format(lastSync.toLocal()) : l10n.never),
                  ),
                  // The current device is disconnected on the sync screen instead
                  trailing: session.isCurrent
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.delete_outline),
                          tooltip: l10n.removeDevice,
                          onPressed: _isBusy ? null : () => _removeSession(session, name),
                        ),
                );
              }),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _isBusy ? null : _addDevice,
                icon: const Icon(Icons.add_to_queue),
                label: Text(l10n.addDevice),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
