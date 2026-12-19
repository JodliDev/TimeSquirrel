import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/server_services_provider.dart';
import 'join_code_dialog.dart';

/// Lets the user confirm the join code of another device, which then gets access to the account of [syncState]
class AddDeviceCard extends ConsumerStatefulWidget {
  final SyncState syncState;

  const AddDeviceCard({super.key, required this.syncState});

  @override
  ConsumerState<AddDeviceCard> createState() => _AddDeviceCardState();
}

class _AddDeviceCardState extends ConsumerState<AddDeviceCard> {
  bool _isBusy = false;
  String? _error;

  Future<void> _addDevice() async {
    final joinCode = await showDialog<String>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return JoinCodeDialog(title: l10n.addDevice, confirmLabel: l10n.add);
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
            Text(l10n.addDevice, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              l10n.addDeviceDescription,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _isBusy ? null : _addDevice,
                icon: _isBusy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_to_queue),
                label: Text(l10n.addDevice),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
