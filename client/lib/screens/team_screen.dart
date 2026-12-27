import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../drawer.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/projects_provider.dart';
import '../providers/server_services_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/team_info_provider.dart';
import '../purchases/purchase_values.dart';
import '../services/sync_service.dart';
import '../services/team_service.dart';
import '../widgets/join_code_dialog.dart';
import '../widgets/error_dialog.dart';
import '../widgets/member_avatar.dart';
import '../widgets/purchase_activation.dart';
import '../widgets/project_dialog.dart';
import '../widgets/team_permissions_dialog.dart';
import 'home_screen.dart';
import 'projects_screen.dart';
import 'shop_screen.dart';
import 'team_statistics_tab.dart';
import 'server_sync_screen.dart';

/// How often the status of a pending team request is checked while the screen is open

/// Shows the team of the user (see TeamService on the server). Teams need a sync account.
/// The screen has the states: no team, request pending and joined team.
class TeamScreen extends ConsumerStatefulWidget {
  static const path = '/team';

  const TeamScreen({super.key});

  @override
  ConsumerState<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends ConsumerState<TeamScreen> {
  @override
  void initState() {
    super.initState();
    // Members could have changed since the team info was loaded. If it was not loaded yet, it is loaded from the
    // server anyway once it is watched
    if (ref.exists(teamInfoProvider)) {
      ref.read(teamInfoProvider.notifier).reload().then((_) {}, onError: (_) {
        // The previous info is kept
      });
    }
  }

  Widget _buildScaffolding(
    BuildContext context,
    Widget body, {
    String? teamLabel,
    TabBar? tabBar,
    FloatingActionButton? floatingActionButton,
  }) {
    final l10n = AppLocalizations.of(context)!;

    return DefaultTabController(
      length: tabBar?.tabs.length ?? 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(teamLabel == null || teamLabel.isEmpty ? l10n.team : teamLabel),
          actions: [if (ref.watch(syncStateProvider).value?.enabled == true) const _SyncButton()],
          bottom: tabBar,
        ),
        drawer: const CategoriesDrawer(),
        body: body,
        // Only on the projects tab
        floatingActionButton: floatingActionButton == null ? null : _OnFirstTab(child: floatingActionButton),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final syncState = ref.watch(syncStateProvider);
    final teamState = ref.watch(teamStateProvider);

    if (syncState.isLoading || teamState.isLoading) {
      return _buildScaffolding(context, const Center(child: CircularProgressIndicator()));
    }
    if (syncState.value?.enabled != true) {
      // The team is only known after a sync
      return _buildScaffolding(context, const _NoSyncView());
    }
    final team = teamState.value!;
    if (!team.isMember) {
      return _buildScaffolding(
        context,
        team.joinRequest != null
            ? _PendingRequestView(syncState: syncState.value!, request: team.joinRequest!)
            : _NoTeamView(syncState: syncState.value!, teamState: team),
      );
    }

    // Keeps showing the previous info while it is reloaded (e.g. after a sync)
    final info = ref.watch(teamInfoProvider);
    final teamInfo = info.value;
    if (teamInfo == null) {
      return _buildScaffolding(
        context,
        Center(
          child: info.hasError && !info.isLoading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(errorMessage(info.error!), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    TextButton(onPressed: () => ref.invalidate(teamInfoProvider), child: Text(l10n.retry)),
                  ],
                )
              : const CircularProgressIndicator(),
        ),
      );
    }

    final showStatistics = team.canViewTeamStatistics;
    return _buildScaffolding(
      context,
      TabBarView(
        children: [
          ProjectList(projectsAsync: ref.watch(teamProjectsProvider)),
          if (showStatistics) TeamStatisticsTab(syncState: syncState.value!, teamState: team, info: teamInfo),
          _TeamSettingsTab(syncState: syncState.value!, teamState: team, info: teamInfo),
        ],
      ),
      teamLabel: teamInfo.teamLabel,
      tabBar: TabBar(tabs: [
        Tab(text: l10n.teamProjects),
        if (showStatistics) Tab(text: l10n.statistics),
        Tab(text: l10n.teamSettings),
      ]),
      floatingActionButton: team.canCreate(projectsTable)
          ? FloatingActionButton.extended(
              onPressed: () => ProjectDialog.show(context, isTeam: true),
              icon: const Icon(Icons.add),
              label: Text(l10n.addTeamProject),
            )
          : null,
    );
  }
}

/// Starts a sync with the server. Shows a progress indicator while a sync is running.
/// The result is shown by the SyncIndicator of the app.
class _SyncButton extends ConsumerWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final isSyncing = ref.watch(syncStatusProvider).value?.type == SyncStatusType.syncing;
    return IconButton(
      tooltip: l10n.syncNow,
      onPressed: isSyncing ? null : () => ref.read(syncServiceProvider).sync(),
      icon: isSyncing
          ? const SizedBox.square(dimension: 24, child: Padding(padding: EdgeInsets.all(2), child: CircularProgressIndicator(strokeWidth: 2)))
          : const Icon(Icons.sync),
    );
  }
}

/// Only shows [child] while the first tab of the [DefaultTabController] is selected
class _OnFirstTab extends StatelessWidget {
  final Widget child;

  const _OnFirstTab({required this.child});

  @override
  Widget build(BuildContext context) {
    final controller = DefaultTabController.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => controller.index == 0 ? child : const SizedBox.shrink(),
    );
  }
}

/// Runs [request] and shows its error in a dialog. Returns null if it failed.
Future<T?> _runRequest<T>(BuildContext context, Future<T> Function() request) async {
  try {
    return await request();
  } catch (e) {
    if (context.mounted) await showErrorDialog(context, errorMessage(e));
    return null;
  }
}

/// Asks for a text (e.g. the name of the team). Returns null if cancelled
Future<String?> _showTextDialog(BuildContext context, {required String title, required String label, String? initialValue}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _TextDialog(title: title, label: label, initialValue: initialValue),
  );
}

class _TextDialog extends StatefulWidget {
  final String title;
  final String label;
  final String? initialValue;

  const _TextDialog({required this.title, required this.label, this.initialValue});

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initialValue);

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

  void _submit() {
    if (_controller.text.trim().isNotEmpty) {
      Navigator.pop(context, _controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: maxTeamLabelLength,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: _controller.text.trim().isEmpty ? null : _submit, child: Text(l10n.save)),
      ],
    );
  }
}

/// Maximum length of the name of a user or team (MAX_LABEL_LENGTH on the server)
const maxTeamLabelLength = 100;

class _NoSyncView extends StatelessWidget {
  const _NoSyncView();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.teamDescription, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 16),
            Text(l10n.teamNeedsSync, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => context.push(ServerSyncScreen.path), child: Text(l10n.teamSetUpSync)),
          ],
        ),
      ),
    );
  }
}

/// Lets the user enter their name and create or join a team
class _NoTeamView extends ConsumerStatefulWidget {
  final SyncState syncState;
  final TeamState teamState;

  const _NoTeamView({required this.syncState, required this.teamState});

  @override
  ConsumerState<_NoTeamView> createState() => _NoTeamViewState();
}

class _NoTeamViewState extends ConsumerState<_NoTeamView> {
  late final _nameController = TextEditingController(text: widget.teamState.userLabel);
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(TeamService teamService) action) async {
    setState(() => _isBusy = true);
    final teamService = ref.read(teamServiceProvider);
    await _runRequest(context, () async {
      await teamService.saveUserLabel(widget.syncState, _nameController.text);
      await action(teamService);
    });
    if (mounted) {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _join() => _run((teamService) => teamService.requestTeam(widget.syncState));

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context)!;
    final teamLabel = await _showTextDialog(context, title: l10n.createTeam, label: l10n.teamName);
    if (teamLabel == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.createTeam),
        content: Text(l10n.createTeamConfirmation(teamLabel)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.createTeam)),
        ],
      ),
    );
    if (confirmed ?? false) {
      await _run((teamService) async {
        await teamService.createTeam(widget.syncState, teamLabel);
        // Sets up the team
        await ref.read(syncServiceProvider).syncAfterCurrent();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final canSubmit = !_isBusy && _nameController.text.trim().isNotEmpty;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.team, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(l10n.teamDescription, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        TextField(
          controller: _nameController,
          maxLength: maxTeamLabelLength,
          decoration: InputDecoration(labelText: l10n.teamUserName, helperText: l10n.teamUserNameDescription),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: canSubmit ? _join : null,
                icon: const Icon(Icons.group_add_outlined),
                label: Text(l10n.joinTeam),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: canSubmit ? _create : null,
                icon: const Icon(Icons.groups_outlined),
                label: Text(l10n.createTeam),
              ),
            ),
          ],
        ),
        if (_isBusy) ...[
          const SizedBox(height: 16),
          const Center(child: CircularProgressIndicator()),
        ],
      ],
    );
  }
}

/// Shows the join code of [request] until an admin of the team approved it. An approved request adds the user to the
/// team on the server, which the client notices with the next sync (when opened or refreshed by the user)
class _PendingRequestView extends ConsumerStatefulWidget {
  final SyncState syncState;
  final TeamJoinRequest request;

  const _PendingRequestView({required this.syncState, required this.request});

  @override
  ConsumerState<_PendingRequestView> createState() => _PendingRequestViewState();
}

class _PendingRequestViewState extends ConsumerState<_PendingRequestView> {
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh(showErrors: false));
  }

  /// Syncs to find out whether the request was approved (the request is removed once the team arrived)
  Future<void> _refresh({bool showErrors = true}) async {
    if (widget.request.isExpired) {
      await ref.read(AppDatabase.provider).teamStates.saveJoinRequest(null);
      return;
    }
    await _run(() async {
      final result = await ref.read(syncServiceProvider).syncAfterCurrent();
      if (!result.success && showErrors) {
        throw Exception(result.message ?? '');
      }
    });
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    await _runRequest(context, action);
    if (mounted) {
      setState(() => _isBusy = false);
    }
  }

  Future<void> _cancel() {
    return _run(() => ref.read(teamServiceProvider).cancelTeamRequest(widget.syncState, widget.request));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final date = DateFormat.yMMMd().add_Hm().format(widget.request.date);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                Text(l10n.teamRequestPending, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(l10n.teamRequestDate(date), style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
                const SizedBox(height: 16),
                SelectableText(
                  widget.request.joinCode,
                  style: theme.textTheme.displayMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(l10n.teamJoinCodeInstructions, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
                const SizedBox(height: 24),
                if (_isBusy)
                  const CircularProgressIndicator()
                else
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      TextButton(onPressed: _cancel, child: Text(l10n.cancelTeamRequest)),
                      FilledButton.icon(
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.teamRequestRefresh),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _TeamSettingsTab extends ConsumerStatefulWidget {
  final SyncState syncState;
  final TeamState teamState;
  final TeamInfo info;

  const _TeamSettingsTab({required this.syncState, required this.teamState, required this.info});

  @override
  ConsumerState<_TeamSettingsTab> createState() => _TeamSettingsTabState();
}

class _TeamSettingsTabState extends ConsumerState<_TeamSettingsTab> {
  bool _isBusy = false;

  /// The own app user id if it has a team subscription (admins only, see [_loadTeamSubscription])
  String? _ownTeamAppUserId;

  TeamService get _teamService => ref.read(teamServiceProvider);
  bool get _isAdmin => widget.teamState.isAdmin;

  /// The calendar of a member shows the timeblocks of the team and the recordings of the member
  bool get _canViewCalendars =>
      widget.teamState.canRead(timeblocksTable) && widget.teamState.canRead(recordingsTable);

  @override
  void initState() {
    super.initState();
    _loadTeamSubscription();
  }

  /// Loads whether the own app user id has a team subscription that the team could use
  Future<void> _loadTeamSubscription() async {
    if (!_isAdmin) {
      setState(() => _ownTeamAppUserId = null);
      return;
    }
    final use = await loadOwnPurchaseUse(ref);
    final appUserId = use != null && use.forTeam ? use.appUserId : null;
    if (mounted) {
      setState(() => _ownTeamAppUserId = appUserId);
    }
  }

  Future<void> _activateTeamSubscription() async {
    setState(() => _isBusy = true);
    await activateForTeam(context, ref, widget.syncState, _ownTeamAppUserId!);
    if (mounted) {
      await _loadTeamSubscription();
      setState(() => _isBusy = false);
    }
  }

  /// Loads the team info from the server again (see [teamInfoProvider]), which rebuilds this tab with it
  Future<void> _reloadInfo() async {
    try {
      await ref.read(teamInfoProvider.notifier).reload();
    } catch (_) {
      // The previous info is kept
    }
  }

  /// Runs [action] and reloads the team info afterwards. Returns false if [action] failed.
  Future<bool> _run(Future<void> Function() action) async {
    setState(() => _isBusy = true);
    final success = await _runRequest(context, () async {
      await action();
      return true;
    });
    if (mounted) {
      await _reloadInfo();
      setState(() => _isBusy = false);
    }
    return success ?? false;
  }

  Future<void> _addMember() async {
    final l10n = AppLocalizations.of(context)!;
    if (widget.info.isFull) {
      await _offerTeamUpgrade();
      return;
    }
    final joinCode = await showDialog<String>(
      context: context,
      builder: (context) => JoinCodeDialog(
        title: l10n.addTeamMember,
        description: l10n.addTeamMemberDescription,
        confirmLabel: l10n.add,
      ),
    );
    if (joinCode == null || !mounted) return;

    final userLabel = await _runRequest(context, () => _teamService.searchTeamRequest(widget.syncState, joinCode));
    // A claimed but unconfirmed request can not be used by anyone else and expires
    if (userLabel == null || !mounted || !await _confirm(l10n.addTeamMember, l10n.addTeamMemberConfirmation(userLabel), l10n.add)) {
      return;
    }
    if (await _run(() => _teamService.approveTeamRequest(widget.syncState, joinCode)) && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l10n.addTeamMemberSuccess(userLabel))));
    }
  }

  /// Explains that the team subscription allows no more members and offers to open the shop
  Future<void> _offerTeamUpgrade() async {
    final l10n = AppLocalizations.of(context)!;
    final upgrade = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.teamFullTitle),
        content: Text(l10n.teamFullDescription(widget.info.memberLimit!)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.teamFullUpgrade)),
        ],
      ),
    );
    if (upgrade == true && mounted) {
      await context.push(ShopScreen.location(PurchaseOption.teamUnlimited));
    }
  }

  Future<void> _changeLabel() async {
    final l10n = AppLocalizations.of(context)!;
    final teamLabel = await _showTextDialog(context, title: l10n.teamName, label: l10n.teamName, initialValue: widget.info.teamLabel);
    if (teamLabel != null) {
      await _run(() => _teamService.setTeamLabel(widget.syncState, teamLabel));
    }
  }

  Future<void> _changeUserLabel() async {
    final l10n = AppLocalizations.of(context)!;
    final userLabel = await _showTextDialog(
      context,
      title: l10n.changeTeamUserName,
      label: l10n.teamUserName,
      initialValue: widget.teamState.userLabel,
    );
    if (userLabel != null) {
      // Reloads the members, which show the new name
      await _run(() => _teamService.saveUserLabel(widget.syncState, userLabel));
    }
  }

  Future<void> _changePermissions(TeamMember member) async {
    final isSelf = member.userId == widget.syncState.userId;
    final result = await TeamPermissionsDialog.show(
      context,
      userLabel: member.userLabel,
      permissions: member.permissions ?? const TeamPermissions(),
      canRemove: !isSelf,
    );
    if (result == null || !mounted) {
      return;
    }
    final permissions = result.permissions;
    if (result.remove) {
      await _removeMember(member);
    } else if (permissions != null && permissions != member.permissions) {
      await _run(() async {
        await _teamService.setTeamPermissions(widget.syncState, member.userId, permissions);
        if (member.userId == widget.syncState.userId) {
          // Applies the own permissions
          await ref.read(syncServiceProvider).syncAfterCurrent();
        }
      });
    }
  }

  Future<void> _removeMember(TeamMember member) async {
    final l10n = AppLocalizations.of(context)!;
    if (await _confirm(l10n.removeTeamMember, l10n.removeTeamMemberConfirmation(member.userLabel), l10n.remove)) {
      await _run(() => _teamService.removeTeamMember(widget.syncState, member.userId));
    }
  }

  Future<void> _leave() async {
    final l10n = AppLocalizations.of(context)!;
    final members = widget.info.members;
    final isLastMember = members.length <= 1;
    final isLastAdmin = _isAdmin && !members.any((m) => m.userId != widget.syncState.userId && (m.permissions?.isAdmin ?? false));
    if (!isLastMember && isLastAdmin) {
      // The server refuses it, the team would be left without admin
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.leaveTeam),
          content: Text(l10n.leaveTeamLastAdmin),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok))],
        ),
      );
      return;
    }
    final message = isLastMember ? l10n.leaveTeamDeleteConfirmation : l10n.leaveTeamConfirmation;
    if (await _confirm(l10n.leaveTeam, message, l10n.leaveTeam)) {
      await _run(() async {
        await _teamService.leaveTeam(widget.syncState);
        // Removes the team projects
        await ref.read(syncServiceProvider).syncAfterCurrent();
      });
    }
  }

  Future<bool> _confirm(String title, String message, String confirmLabel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(confirmLabel)),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  Widget _buildMember(AppLocalizations l10n, TeamMember member, Color color) {
    final isSelf = member.userId == widget.syncState.userId;
    final name = isSelf ? l10n.teamMemberSelf(member.userLabel) : member.userLabel;
    final permissions = member.permissions ?? const TeamPermissions();
    final teamPermissionSummary = teamPermissionsSummary(l10n, permissions);
    return ListTile(
      leading: MemberAvatar(label: member.userLabel, color: color, isAdmin: permissions.isAdmin),
      title: Text(name),
      // Permissions of others are only known to admins
      subtitle: _isAdmin ? Text(teamPermissionSummary.isEmpty ? l10n.teamNoPermissions : teamPermissionSummary) : null,
      trailing: !_isAdmin && !_canViewCalendars
          ? null
          : PopupMenuButton<String>(
              enabled: !_isBusy,
              onSelected: (value) => switch (value) {
                'calendar' => context.push(HomeScreen.memberLocation(member)),
                _ => _changePermissions(member),
              },
              itemBuilder: (context) => [
                if (_canViewCalendars) PopupMenuItem(value: 'calendar', child: Text(l10n.viewTeamMemberCalendar)),
                if (_isAdmin) PopupMenuItem(value: 'permissions', child: Text(l10n.changeTeamPermissions)),
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final colors = memberColors(widget.info.members.map((member) => member.userId));

    return RefreshIndicator(
      onRefresh: _reloadInfo,
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          ListTile(
            leading: const Icon(Icons.groups_outlined),
            title: Text(widget.info.teamLabel),
            subtitle: Text(l10n.teamName),
            trailing: _isAdmin
                ? IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: l10n.changeTeamName,
                    onPressed: _isBusy ? null : _changeLabel,
                  )
                : null,
          ),
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: Text(widget.teamState.userLabel ?? ''),
            subtitle: Text(l10n.teamUserNameDescription),
            trailing: IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: l10n.changeTeamUserName,
              onPressed: _isBusy ? null : _changeUserLabel,
            ),
          ),
          if (_isAdmin && _ownTeamAppUserId != null)
            ListTile(
              leading: const Icon(Icons.workspace_premium_outlined),
              title: Text(l10n.teamSubscription),
              subtitle: Text(l10n.teamSubscriptionUse),
              enabled: !_isBusy,
              onTap: _activateTeamSubscription,
            ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              widget.info.memberLimit == null
                  ? l10n.teamMembers
                  : l10n.teamMembersWithLimit(widget.info.members.length, widget.info.memberLimit!),
              style: theme.textTheme.titleMedium,
            ),
          ),
          for (final member in widget.info.members) _buildMember(l10n, member, colors[member.userId]!),
          if (_isAdmin)
            ListTile(
              leading: const Icon(Icons.person_add_outlined),
              title: Text(l10n.addTeamMember),
              subtitle: Text(l10n.addTeamMemberDescription),
              enabled: !_isBusy,
              onTap: _addMember,
            ),
          const Divider(),
          ListTile(
            leading: Icon(Icons.logout, color: theme.colorScheme.error),
            title: Text(l10n.leaveTeam, style: TextStyle(color: theme.colorScheme.error)),
            enabled: !_isBusy,
            onTap: _leave,
          ),
        ],
      ),
    );
  }
}
