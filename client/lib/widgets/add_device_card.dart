import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/sync_service_provider.dart';

/// Number of digits of a join code
const joinCodeLength = 5;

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
    final joinCode = await showDialog<int>(
      context: context,
      builder: (context) => const _JoinCodeDialog(),
    );
    if (joinCode == null) {
      return;
    }

    final syncService = ref.read(syncServiceProvider);
    final newDescription = await _request(() => syncService.searchDevice(widget.syncState, joinCode));
    // A claimed but unconfirmed request can not be used by anyone else and expires
    if (newDescription == null || !mounted || !await _confirmNewDevice(newDescription)) {
      return;
    }
    final approved = await _request(() async {
      await syncService.approveDevice(widget.syncState, joinCode);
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
              child: ElevatedButton.icon(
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

/// Asks for the join code that is shown on the other device. Returns null when cancelled
class _JoinCodeDialog extends StatefulWidget {
  const _JoinCodeDialog();

  @override
  State<_JoinCodeDialog> createState() => _JoinCodeDialogState();
}

class _JoinCodeDialogState extends State<_JoinCodeDialog> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int? get _joinCode => _controller.text.length == joinCodeLength ? int.tryParse(_controller.text) : null;

  void _submit() {
    final joinCode = _joinCode;
    if (joinCode != null) {
      Navigator.pop(context, joinCode);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.addDevice),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        maxLength: joinCodeLength,
        decoration: InputDecoration(labelText: l10n.joinCode),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _joinCode == null ? null : _submit,
          child: Text(l10n.add),
        ),
      ],
    );
  }
}
