import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/sync_service_provider.dart';
import '../services/sync_service.dart';
import 'delete_confirmation_dialog.dart';

/// Shows the CalDAV urls of the sync server at [serverUrl] and manages the logins of calendar apps.
/// Requires a login on that server (see [SyncService.login]).
class CalDavAccessCard extends ConsumerStatefulWidget {
  final String serverUrl;
  final int userId;

  const CalDavAccessCard({super.key, required this.serverUrl, required this.userId});

  @override
  ConsumerState<CalDavAccessCard> createState() => _CalDavAccessCardState();
}

class _CalDavAccessCardState extends ConsumerState<CalDavAccessCard> {
  List<CalDavLogin>? _logins;
  String? _error;
  bool _isBusy = false;

  static final _dateFormat = DateFormat('yyyy-MM-dd HH:mm');

  SyncService get _syncService => ref.read(syncServiceProvider);

  @override
  void initState() {
    super.initState();
    _loadLogins();
  }

  Future<void> _loadLogins() async {
    try {
      final logins = await _syncService.getCalDavLogins();
      if (mounted) {
        setState(() {
          _logins = logins;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
    }
  }

  /// Runs [action] and reloads the logins afterwards. Errors are shown in a snackbar.
  Future<void> _change(Future<void> Function() action) async {
    setState(() => _isBusy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    }
    await _loadLogins();
    if (mounted) {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _addLogin() async {
    final description = await showDialog<String>(
      context: context,
      builder: (context) => const _AddLoginDialog(),
    );
    if (description == null) return;

    await _change(() async {
      final credentials = await _syncService.createCalDavLogin(description);
      if (mounted) {
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (context) => _CredentialsDialog(
            userName: credentials.userName,
            password: credentials.password,
            serverUrl: normalizeServerUrl(widget.serverUrl),
          ),
        );
      }
    });
  }

  Future<void> _deleteLogin(CalDavLogin login) async {
    final l10n = AppLocalizations.of(context)!;
    if (!await showDeleteConfirmation(context, l10n.deleteCalDavLogin, l10n.deleteCalDavLoginConfirmation(login.description))) {
      return;
    }
    await _change(() => _syncService.deleteCalDavLogin(login.id));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final logins = _logins;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.calDavAccess, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(l10n.calDavAccessDescription),
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error))
            else if (logins == null)
              const Center(child: CircularProgressIndicator())
            else if (logins.isEmpty)
              Text(l10n.noCalDavLogins, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor))
            else
              for (final login in logins)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.key),
                  title: Text(login.description),
                  subtitle: Text(l10n.lastSync(login.lastSync != null ? _dateFormat.format(login.lastSync!) : l10n.never)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: l10n.delete,
                    onPressed: _isBusy ? null : () => _deleteLogin(login),
                  ),
                ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _isBusy || logins == null ? null : _addLogin,
                icon: const Icon(Icons.add),
                label: Text(l10n.addCalDavLogin),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the name of a new login. Returns null if the user cancelled.
class _AddLoginDialog extends StatefulWidget {
  const _AddLoginDialog();

  @override
  State<_AddLoginDialog> createState() => _AddLoginDialogState();
}

class _AddLoginDialogState extends State<_AddLoginDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_controller.text.trim().isNotEmpty) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.addCalDavLogin),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: l10n.calDavLoginName,
          hintText: l10n.calDavLoginNameHint,
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: _controller.text.trim().isEmpty ? null : _submit,
          child: Text(l10n.add),
        ),
      ],
    );
  }
}

/// Shows the credentials of a new login. They can not be shown again.
class _CredentialsDialog extends StatelessWidget {
  final String userName;
  final String password;
  final String serverUrl;

  const _CredentialsDialog({
    required this.userName,
    required this.password,
    required this.serverUrl
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final baseUrl = normalizeServerUrl(serverUrl);
    return AlertDialog(
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CopyableValue(label: l10n.calDavServerUrl, value: '$baseUrl/caldav/'),
          _CopyableValue(label: l10n.calDavCalendarUrl, value: '$baseUrl/caldav/calendars/$userName/timeblocks/'),
          const SizedBox(height: 16),
          Text(l10n.credentials, style: theme.textTheme.titleLarge),
          _CopyableValue(label: l10n.username, value: userName),
          _CopyableValue(label: l10n.password, value: password),
          const SizedBox(height: 8),
          Text(
            l10n.calDavLoginCreatedNote,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.done),
        ),
      ],
    );
  }
}

/// A labeled value that can be selected and copied to the clipboard.
class _CopyableValue extends StatelessWidget {
  final String label;
  final String value;

  const _CopyableValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: SelectableText(value),
      trailing: IconButton(
        icon: const Icon(Icons.copy),
        tooltip: l10n.copyToClipboard,
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: value));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.copiedToClipboard)));
          }
        },
      ),
    );
  }
}
