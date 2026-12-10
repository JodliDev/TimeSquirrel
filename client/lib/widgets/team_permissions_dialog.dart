import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';

/// Result of [TeamPermissionsDialog]: either new [permissions] or [remove] the member from the team
class TeamPermissionsDialogResult {
  final TeamPermissions? permissions;
  final bool remove;

  const TeamPermissionsDialogResult.save(TeamPermissions this.permissions) : remove = false;
  const TeamPermissionsDialogResult.remove() : permissions = null, remove = true;
}

/// A row of the permission table. Null keys are cells without a permission of their own
/// (team projects are always visible, recordings of others can only be changed by admins).
typedef _PermissionRow = ({String label, String? read, String? write, String? create});

/// Lets team admins change the permissions of the member [userLabel] with a table of the permissions per table.
/// Returns null if cancelled.
class TeamPermissionsDialog extends StatefulWidget {
  final String userLabel;
  final TeamPermissions initialPermissions;

  /// Whether the member can be removed (not the user itself)
  final bool canRemove;

  const TeamPermissionsDialog({
    super.key,
    required this.userLabel,
    required this.initialPermissions,
    required this.canRemove,
  });

  static Future<TeamPermissionsDialogResult?> show(
    BuildContext context, {
    required String userLabel,
    required TeamPermissions permissions,
    required bool canRemove,
  }) {
    return showDialog<TeamPermissionsDialogResult>(
      context: context,
      builder: (context) => TeamPermissionsDialog(userLabel: userLabel, initialPermissions: permissions, canRemove: canRemove),
    );
  }

  @override
  State<TeamPermissionsDialog> createState() => _TeamPermissionsDialogState();
}

class _TeamPermissionsDialogState extends State<TeamPermissionsDialog> {
  /// The permissions by their key (see [TeamPermissions.toJson])
  late final Map<String, dynamic> _permissions = widget.initialPermissions.toJson();

  bool get _isAdmin => _permissions['isAdmin'] == true;

  /// Read permissions that are implied by a write permission
  static const _impliedRead = {'writeTasks': 'readTasks', 'writeTimeblocks': 'readTimeblocks'};

  bool _isImplied(String key) =>
      _isAdmin || _impliedRead.entries.any((e) => e.value == key && _permissions[e.key] == true);

  void _set(String key, bool value) {
    setState(() {
      _permissions[key] = value;
      // Keeps the read permission if the write permission is removed again
      final read = _impliedRead[key];
      if (read != null && value) {
        _permissions[read] = true;
      }
    });
  }

  Widget _buildCell(String? key, {bool alwaysOn = false}) {
    if (key == null) {
      return Checkbox(value: alwaysOn || _isAdmin, onChanged: null);
    }
    final implied = _isImplied(key);
    return Checkbox(
      value: implied || _permissions[key] == true,
      onChanged: implied ? null : (value) => _set(key, value ?? false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final List<_PermissionRow> rows = [
      (label: l10n.tasks, read: 'readTasks', write: 'writeTasks', create: 'createTasks'),
      (label: l10n.timeblocks, read: 'readTimeblocks', write: 'writeTimeblocks', create: 'createTimeblocks'),
      (label: l10n.projects, read: null, write: 'writeProjects', create: 'createProjects'),
      // One permission to create recordings and to receive the ones of others
      (label: l10n.recordings, read: 'recordings', write: null, create: 'recordings'),
    ];
    Widget header(String text) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Text(text, textAlign: TextAlign.center, style: theme.textTheme.labelMedium),
        );

    return AlertDialog(
      title: Text(l10n.teamPermissionsOf(widget.userLabel)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.teamPermissionAdmin),
              subtitle: Text(l10n.teamPermissionAdminDescription),
              value: _isAdmin,
              onChanged: (value) => _set('isAdmin', value),
            ),
            const SizedBox(height: 8),
            Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FlexColumnWidth(1.4)},
              children: [
                TableRow(children: [
                  const SizedBox.shrink(),
                  header(l10n.teamPermissionRead),
                  header(l10n.teamPermissionWriteOthers),
                  header(l10n.teamPermissionCreate),
                ]),
                for (final row in rows)
                  TableRow(children: [
                    Text(row.label),
                    _buildCell(row.read, alwaysOn: row.read == null),
                    _buildCell(row.write),
                    _buildCell(row.create),
                  ]),
              ],
            ),
            const SizedBox(height: 8),
            Text(l10n.teamPermissionsDescription, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
          ],
        ),
      ),
      actions: [
        if (widget.canRemove)
          TextButton(
            onPressed: () => Navigator.pop(context, const TeamPermissionsDialogResult.remove()),
            child: Text(l10n.removeTeamMember, style: TextStyle(color: theme.colorScheme.error)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(
          onPressed: () => Navigator.pop(context, TeamPermissionsDialogResult.save(TeamPermissions.fromJson(_permissions))),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}

/// Short summary of [permissions] for the list of team members
String teamPermissionsSummary(AppLocalizations l10n, TeamPermissions permissions) {
  if (permissions.isAdmin) {
    return l10n.teamPermissionAdmin;
  }
  String describe(String table, String label) {
    final parts = [
      if (permissions.canRead(table)) l10n.teamPermissionRead,
      if (permissions.canWriteOthers(table)) l10n.teamPermissionWriteOthers,
      if (permissions.canCreate(table)) l10n.teamPermissionCreate,
    ];
    return parts.isEmpty ? '' : '$label: ${parts.join(', ')}';
  }
  return [
    describe(tasksTable, l10n.tasks),
    describe(timeblocksTable, l10n.timeblocks),
    // Projects are always readable
    if (permissions.canWriteOthers(projectsTable) || permissions.canCreate(projectsTable)) describe(projectsTable, l10n.projects),
    describe(recordingsTable, l10n.recordings),
  ].where((part) => part.isNotEmpty).join(' · ');
}
