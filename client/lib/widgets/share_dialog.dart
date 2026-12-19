import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/server_services_provider.dart';
import '../providers/sync_service_provider.dart';
import '../services/web_service.dart';
import '../share_link/share.dart';
import 'copyable_value.dart';

/// The share links of a personal project or task (see [ShareType]): Anyone who holds a link can open the shared tasks
/// in the browser, with the permissions of the link (see [Share]). Links can be created, changed and deleted here.
/// Needs the sync, since the tasks are loaded from the server.
class ShareDialog extends ConsumerStatefulWidget {
  final ShareType shareType;

  /// syncIdHash of the shared project or task
  final String entryIdHash;

  /// Name of the shared project or title of the shared task
  final String name;
  final bool isTeam;

  const ShareDialog({
    super.key,
    required this.shareType,
    required this.entryIdHash,
    required this.name,
    required this.isTeam,
  });

  static Future<void> showForProject(BuildContext context, Project project) {
    return showDialog<void>(
      context: context,
      builder: (context) => ShareDialog(
        shareType: ShareType.project,
        entryIdHash: project.syncIdHash,
        name: project.name,
        isTeam: project.isTeam,
      ),
    );
  }

  static Future<void> showForTask(BuildContext context, Task task) {
    return showDialog<void>(
      context: context,
      builder: (context) => ShareDialog(
        shareType: ShareType.task,
        entryIdHash: task.syncIdHash,
        name: task.title,
        isTeam: task.isTeam,
      ),
    );
  }

  /// Whether an entry can be shared with [syncState]: only personal entries ([isTeam] is false), and only with the sync
  static bool canShare({required bool isTeam, required SyncState? syncState}) =>
      !isTeam && syncState != null && syncState.enabled && syncState.userId != null;

  @override
  ConsumerState<ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<ShareDialog> {
  List<Share>? _shares;
  Object? _error;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<SyncState?> get _syncState => ref.read(AppDatabase.provider).syncStates.getSyncState();

  Future<void> _load() async {
    final syncState = await _syncState;
    if (syncState == null) return;
    try {
      final shares = await ref.read(shareServiceProvider).loadShares(syncState, widget.shareType, widget.entryIdHash);
      if (mounted) {
        setState(() {
          _shares = shares;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Runs [request] and shows its error in a snack bar
  Future<T?> _send<T>(Future<T> Function(SyncState syncState) request) async {
    final syncState = await _syncState;
    if (syncState == null) return null;
    try {
      return await request(syncState);
    } catch (e) {
      if (mounted) {
        final l10n = AppLocalizations.of(context)!;
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(e is ServerException ? e.message : l10n.errorPrefix(e.toString()))));
      }
      return null;
    }
  }

  void _replace(Share share) {
    setState(() => _shares = [
      for (final existing in _shares ?? const <Share>[])
        existing.shareId == share.shareId ? share : existing,
    ]);
  }

  /// New links are read only, their permissions can be changed right away
  Future<void> _create() async {
    setState(() => _isCreating = true);
    final share = await _send((state) =>
        ref.read(shareServiceProvider).createShare(state, widget.shareType, widget.entryIdHash, const SharePermissions()));
    if (!mounted) return;
    setState(() {
      _isCreating = false;
      if (share != null) _shares = [...?_shares, share];
    });
  }

  Future<void> _setPermissions(Share share, SharePermissions permissions) async {
    final updated = await _send((state) =>
        ref.read(shareServiceProvider).updateShare(state, share.shareId, permissions: permissions));
    if (updated != null && mounted) _replace(updated);
  }

  /// Links expire at the end of the picked day
  Future<void> _pickExpiry(Share share) async {
    final today = normalizeDate(clock.now());
    final current = share.expires == null ? null : normalizeDate(share.expires!.subtract(const Duration(milliseconds: 1)));
    final picked = await showDatePicker(
      context: context,
      initialDate: current != null && !current.isBefore(today) ? current : today,
      firstDate: today,
      lastDate: DateTime(today.year + 10),
    );
    if (picked == null) return;
    await _setExpiry(share, DateTime(picked.year, picked.month, picked.day + 1));
  }

  Future<void> _setExpiry(Share share, DateTime? expires) async {
    final updated = await _send((state) => ref
        .read(shareServiceProvider)
        .updateShare(state, share.shareId, changeExpires: true, expires: expires));
    if (updated != null && mounted) _replace(updated);
  }

  Future<void> _delete(Share share) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteShareLink),
        content: Text(l10n.deleteShareLinkConfirmation),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete, style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final deleted = await _send((state) async {
      await ref.read(shareServiceProvider).deleteShare(state, share.shareId);
      return true;
    });
    if (deleted == true && mounted) {
      setState(() => _shares = [...?_shares]..removeWhere((s) => s.shareId == share.shareId));
    }
  }

  Widget _buildShare(AppLocalizations l10n, SyncState syncState, Share share) {
    final theme = Theme.of(context);
    final expires = share.expires;
    final isExpired = share.isExpired(clock.now());
    final permissions = share.permissions;
    final isTask = widget.shareType == ShareType.task;
    Widget permissionChip(String label, bool selected, SharePermissions Function(bool value) change) => FilterChip(
          label: Text(label),
          selected: selected,
          onSelected: (value) => _setPermissions(share, change(value)),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: CopyableValue(label: l10n.shareLink, value: share.link(syncState.url))),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: l10n.deleteShareLink,
                  onPressed: () => _delete(share),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                InputChip(
                  avatar: Icon(Icons.event_busy, color: isExpired ? theme.colorScheme.error : null),
                  label: Text(
                    expires == null
                        ? l10n.shareNeverExpires
                        : (isExpired ? l10n.shareExpiredOn : l10n.shareExpiresOn)(
                        DateFormat.yMMMEd().format(expires.subtract(const Duration(milliseconds: 1)))),
                    style: isExpired ? TextStyle(color: theme.colorScheme.error) : null,
                  ),
                  tooltip: l10n.shareExpiry,
                  onPressed: () => _pickExpiry(share),
                  onDeleted: expires == null ? null : () => _setExpiry(share, null),
                  deleteButtonTooltipMessage: l10n.shareRemoveExpiry,
                ),
                // The link of a task can neither add tasks nor delete its task
                if (!isTask)
                  permissionChip(l10n.shareCanCreate, share.canCreate, (value) => permissions.copyWith(canCreate: value)),
                permissionChip(isTask ? l10n.shareCanEditTask : l10n.shareCanEdit, share.canEdit,
                    (value) => permissions.copyWith(canEdit: value)),
                if (!isTask)
                  permissionChip(l10n.shareCanDelete, share.canDelete, (value) => permissions.copyWith(canDelete: value)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final syncState = ref.watch(syncStateProvider).value;
    final shares = _shares;
    final error = _error;

    final Widget content;
    final isTask = widget.shareType == ShareType.task;
    if (syncState == null || !ShareDialog.canShare(isTeam: widget.isTeam, syncState: syncState)) {
      content = Text(l10n.shareNeedsSync);
    } else if (error != null) {
      content = Text(error is ServerException ? error.message : l10n.errorPrefix(error.toString()));
    } else if (shares == null) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(isTask ? l10n.shareTaskDescription : l10n.shareProjectDescription),
          const SizedBox(height: 16),
          for (final share in shares) _buildShare(l10n, syncState, share),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _isCreating ? null : _create,
              icon: const Icon(Icons.add_link),
              label: Text(l10n.createShareLink),
            ),
          ),
        ],
      );
    }

    return AlertDialog(
      title: Text(isTask ? l10n.shareTaskTitle(widget.name) : l10n.shareProjectTitle(widget.name)),
      content: SizedBox(width: 560, child: SingleChildScrollView(child: content)),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(l10n.close)),
      ],
    );
  }
}
