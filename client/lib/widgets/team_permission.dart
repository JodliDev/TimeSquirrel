import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/share_permissions_provider.dart';

/// Returns whether the user is allowed to change an entry of [table] that was created by [userId]
/// (see [TeamState.canEdit], or the permissions of an opened share link, see [sharePermissionsProvider]).
/// Shows a dialog if not.
Future<bool> ensureCanEdit(
  BuildContext context,
  WidgetRef ref, {
  required String table,
  required bool isTeam,
  required int? userId,
}) async {
  final share = ref.read(sharePermissionsProvider);
  if (share != null) {
    if (share.canEdit) return true;
    if (context.mounted) await _showNoPermissionDialog(context, AppLocalizations.of(context)!.shareNoEditPermission);
    return false;
  }
  if (!isTeam) {
    return true;
  }
  final db = ref.read(AppDatabase.provider);
  final ownUserId = (await db.syncStates.getSyncState())?.userId;
  final team = await db.teamStates.getTeamState();
  if (team.canEdit(ownUserId: ownUserId, table: table, isTeam: isTeam, userId: userId)) {
    return true;
  }
  if (context.mounted) {
    final l10n = AppLocalizations.of(context)!;
    await _showNoPermissionDialog(context, table == recordingsTable ? l10n.teamNoPermissionRecording : l10n.teamNoPermission);
  }
  return false;
}

/// Returns whether entries of [table] can be added to the project with the syncIdHash [projectHashId]
/// (see [ProjectDao.canCreateIn], or the permissions of an opened share link, see [sharePermissionsProvider]).
/// Shows a dialog if not.
Future<bool> ensureCanCreate(BuildContext context, WidgetRef ref, {required String projectHashId, required String table}) async {
  final share = ref.read(sharePermissionsProvider);
  if (share != null) {
    if (share.canCreate) return true;
    if (context.mounted) await _showNoPermissionDialog(context, AppLocalizations.of(context)!.shareNoCreatePermission);
    return false;
  }
  if (await ref.read(AppDatabase.provider).projectDao.canCreateIn(projectHashId, table)) {
    return true;
  }
  if (context.mounted) {
    await _showNoPermissionDialog(context, AppLocalizations.of(context)!.teamNoCreatePermission);
  }
  return false;
}

Future<void> _showNoPermissionDialog(BuildContext context, String message) {
  return showDialog<void>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(l10n.teamNoPermissionTitle),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok))],
      );
    },
  );
}
