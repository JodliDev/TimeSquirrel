import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';

/// Returns whether the user is allowed to change an entry that was created by [userId] (see [TeamState.canEdit]).
/// Shows a dialog if not. [isRecording] has to be true for recordings, which only admins can change.
Future<bool> ensureCanEdit(
  BuildContext context,
  WidgetRef ref, {
  required bool isTeam,
  required int? userId,
  bool isRecording = false,
}) async {
  if (!isTeam) {
    return true;
  }
  final db = ref.read(AppDatabase.provider);
  final ownUserId = (await db.syncStates.getSyncState())?.userId;
  final team = await db.teamStates.getTeamState();
  if (team.canEdit(ownUserId: ownUserId, isTeam: isTeam, userId: userId, isRecording: isRecording)) {
    return true;
  }
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.teamNoPermissionTitle),
          content: Text(isRecording ? l10n.teamNoPermissionRecording : l10n.teamNoPermission),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok))],
        );
      },
    );
  }
  return false;
}
