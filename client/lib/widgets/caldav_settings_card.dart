import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/projects_provider.dart';
import '../providers/sync_service_provider.dart';
import '../services/sync_service.dart';

/// Settings for the CalDAV access of the account of [syncState] (which needs to be logged in).
/// Shows the CalDAV URLs of the server and lets the user manage the credentials (CalDAV sessions) for calendar apps.
class CalDavSettingsCard extends ConsumerStatefulWidget {
  final SyncState syncState;

  const CalDavSettingsCard({super.key, required this.syncState});

  @override
  ConsumerState<CalDavSettingsCard> createState() => _CalDavSettingsCardState();
}

class _CalDavSettingsCardState extends ConsumerState<CalDavSettingsCard> {
  List<CalDavSession>? _sessions;
  String? _error;
  bool _isBusy = false;
  int? _newSessionId;

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  @override
  void didUpdateWidget(CalDavSettingsCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.syncState.url != widget.syncState.url ||
        oldWidget.syncState.userId != widget.syncState.userId ||
        oldWidget.syncState.token != widget.syncState.token) {
      _loadSessions();
    }
  }

  String get _baseUrl => '${cleanServerUrl(widget.syncState.url)}/caldav';

  String get _calendarHomeUrl => '$_baseUrl/calendars/${widget.syncState.userId}/';

  Future<void> _runRequest(Future<void> Function() request) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await request();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst(RegExp(r'^Exception:\s*'), ''));
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _loadSessions() {
    return _runRequest(() async {
      final sessions = await ref.read(syncServiceProvider).getCalDavSessions(widget.syncState);
      if (mounted) {
        setState(() => _sessions = sessions);
      }
    });
  }

  Future<void> _addSession() async {
    final description = await showDialog<String>(
      context: context,
      builder: (context) => const _AddAccessDialog(),
    );
    if (description == null) {
      return;
    }

    await _runRequest(() async {
      final session = await ref.read(syncServiceProvider).createCalDavSession(widget.syncState, description.trim());
      if (mounted) {
        setState(() {
          _sessions = [...?_sessions, session];
          _newSessionId = session.sessionId;
        });
      }
    });
  }

  Future<void> _deleteSession(CalDavSession session) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.calDavDeleteAccess),
        content: Text(l10n.calDavDeleteAccessConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l10n.delete,
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }

    await _runRequest(() async {
      await ref.read(syncServiceProvider).deleteCalDavSession(widget.syncState, session.sessionId);
      if (mounted) {
        setState(() => _sessions = _sessions?.where((s) => s.sessionId != session.sessionId).toList());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final projects = ref.watch(allProjectsProvider).value ?? <Project>[];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(l10n.calDavAccess, style: theme.textTheme.titleLarge),
                ),
                if (_isBusy)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              l10n.calDavAccessDescription,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
            ),
            const SizedBox(height: 8),
            _CopyableValue(label: l10n.calDavDiscoveryUrl, value: '$_baseUrl/'),
            _CopyableValue(label: l10n.calDavAllCalendarsUrl, value: _calendarHomeUrl),
            for (final project in projects)
              _CopyableValue(
                label: l10n.calDavCalendarUrl(project.name),
                value: '$_calendarHomeUrl${Uri.encodeComponent(project.syncIdHash)}/',
              ),
            const Divider(height: 32),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            if (_sessions != null && _sessions!.isEmpty)
              Text(
                l10n.calDavNoAccessEntries,
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
              ),
            for (final session in _sessions ?? <CalDavSession>[])
              ExpansionTile(
                key: ValueKey(session.sessionId),
                initiallyExpanded: session.sessionId == _newSessionId,
                tilePadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(session.description.isNotEmpty ? session.description : l10n.calDavUnnamedAccess),
                subtitle: Text(
                  l10n.calDavValidUntil(DateFormat('yyyy-MM-dd').format(session.expires)),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.delete,
                  onPressed: _isBusy ? null : () => _deleteSession(session),
                ),
                childrenPadding: const EdgeInsets.only(left: 16, bottom: 8),
                children: [
                  _CopyableValue(label: l10n.username, value: widget.syncState.userId.toString()),
                  _CopyableValue(label: l10n.password, value: session.password),
                ],
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _isBusy ? null : _addSession,
                icon: const Icon(Icons.add),
                label: Text(l10n.calDavAddAccess),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the name of a new CalDAV access entry. Returns null when cancelled
class _AddAccessDialog extends StatefulWidget {
  const _AddAccessDialog();

  @override
  State<_AddAccessDialog> createState() => _AddAccessDialogState();
}

class _AddAccessDialogState extends State<_AddAccessDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.calDavAddAccess),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(labelText: l10n.calDavAccessName),
        onSubmitted: (value) => Navigator.pop(context, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.add),
        ),
      ],
    );
  }
}

/// Shows [label] and a selectable [value] with a button to copy [value] to the clipboard
class _CopyableValue extends StatelessWidget {
  final String label;
  final String value;

  const _CopyableValue({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelMedium?.copyWith(color: theme.hintColor)),
                SelectableText(value, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy, size: 18),
            tooltip: l10n.copy,
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: value));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                  ..clearSnackBars()
                  ..showSnackBar(SnackBar(content: Text(l10n.copiedToClipboard)));
              }
            },
          ),
        ],
      ),
    );
  }
}
