import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:time_squirrel_client/widgets/caldav_settings_card.dart';
import 'package:time_squirrel_client/widgets/cloud_payment_status.dart';
import 'package:time_squirrel_client/widgets/connected_devices_card.dart';
import 'package:time_squirrel_client/widgets/pro_feature.dart';

import '../constants.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../database/sync_state/sync_states.dart';
import '../providers/server_services_provider.dart';
import '../providers/sync_service_provider.dart';
import '../purchases/purchase_values.dart';
import '../services/account_service.dart';
import '../services/server_client.dart';
import '../services/sync_service.dart';
import '../widgets/join_code_dialog.dart';
import '../widgets/error_dialog.dart';
import '../widgets/purchase_activation.dart';
import 'shop_screen.dart';

enum _SyncTarget { cloud, selfHosted }

enum _JoinMethod { device, email }

/// How often the new device checks whether its join request was approved
const joinStatusPollInterval = Duration(seconds: 3);

/// Sets up sync with the cloud server or a self hosted server, either by creating a new account
/// or by joining the account of another device via a join code.
/// If sync is already set up, the optional email address of the account can be changed or the sync can be disconnected.
class ServerSyncScreen extends ConsumerStatefulWidget {
  static const path = '/serverSync';

  const ServerSyncScreen({super.key});

  @override
  ConsumerState<ServerSyncScreen> createState() => _ServerSyncScreenState();
}

class _ServerSyncScreenState extends ConsumerState<ServerSyncScreen> with SingleTickerProviderStateMixin {
  final _deviceNameController = TextEditingController();
  final _domainController = TextEditingController();
  final _emailController = TextEditingController();
  final _emailFocusNode = FocusNode();
  late final TabController _targetTabController;
  bool _isBusy = false;

  /// Whether this device has a subscription that the sync account can use (see [_activatePurchase])
  bool _hasAccountPurchase = false;
  String? _joinCode;

  /// Null while loading
  SyncState? _syncState;
  bool _isLoaded = false;
  bool _isSavingEmail = false;
  String? _emailError;

  /// Incremented when a request is started or cancelled, so that the result of a cancelled request is ignored
  int _attempt = 0;

  /// Join request that was neither accepted nor rejected yet
  ({String baseUrl, String joinSecret})? _pendingJoin;

  late final SyncService _syncService;
  late final AccountService _accountService;

  @override
  void initState() {
    super.initState();
    _syncService = ref.read(syncServiceProvider);
    _accountService = ref.read(accountServiceProvider);
    _targetTabController = TabController(length: _SyncTarget.values.length, vsync: this)
      ..addListener(() => setState(() {}));
    _domainController.addListener(() => setState(() {}));
    _emailFocusNode.addListener(() {
      if (!_emailFocusNode.hasFocus) _saveEmail();
    });
    _loadSyncState();
    _loadAccountPurchase();
  }

  Future<void> _loadAccountPurchase() async {
    final use = await loadOwnPurchaseUse(ref);
    if (mounted) setState(() => _hasAccountPurchase = use?.forAccount ?? false);
  }

  Future<void> _loadSyncState() async {
    final state = await _syncService.getSyncState();
    final deviceName = await _accountService.loadDeviceName();
    if (!mounted) return;
    setState(() {
      _syncState = state;
      _isLoaded = true;
      _deviceNameController.text = deviceName;
      _emailController.text = state?.email ?? '';
      _emailError = null;
    });
  }

  Future<void> _activatePurchase() async {
    await offerPurchaseActivation(context, ref, includeTeam: false);
    // Also loads the payment state that the server reported
    await _loadSyncState();
  }

  @override
  void dispose() {
    _attempt++;
    _rejectPendingJoin();
    _deviceNameController.dispose();
    _domainController.dispose();
    _targetTabController.dispose();
    _emailController.dispose();
    _emailFocusNode.dispose();
    super.dispose();
  }

  bool get _isSetUp => _syncState?.hasCredentials ?? false;

  /// The target of the selected tab
  bool get _cloudSync => _SyncTarget.values[_targetTabController.index] == _SyncTarget.cloud;

  String get _baseUrl => _cloudSync ? cloudUrl : serverUrlFromDomain(_domainController.text);

  /// Saves [credentials], tells the user that sync is set up and leaves the screen
  Future<void> _finish(SyncCredentials credentials) async {
    final cloudSync = _cloudSync;
    await _accountService.saveCredentials(credentials, url: cloudSync ? null : _baseUrl, cloudSync: cloudSync);
    _syncService.sync();
    if (!mounted) return;
    setState(() {
      _joinCode = null;
      _isBusy = false;
    });
    await showDialog<void>(context: context, builder: (_) => _SetUpSuccessDialog(cloudSync: cloudSync));
    if (!mounted) return;
    // The team of the account is only known after the first sync
    await offerPurchaseActivation(context, ref, includeTeam: false);
    if (!mounted) return;

    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      // There is no previous screen, e.g. when the URL was opened directly on web
      await _loadSyncState();
    }
  }

  /// Saves the device name and runs [action] as new attempt. Errors and the end of the attempt are ignored once it was cancelled.
  Future<void> _run(Future<void> Function(bool Function() isCurrent) action) async {
    final attempt = ++_attempt;
    bool isCurrent() => mounted && attempt == _attempt;
    setState(() {
      _isBusy = true;
    });
    try {
      await _accountService.saveDeviceName(_deviceNameController.text);
      if (!isCurrent()) return;
      await action(isCurrent);
    } catch (e) {
      if (isCurrent()) {
        if (mounted) showErrorDialog(context, errorMessage(e));
      }
    } finally {
      if (isCurrent()) {
        setState(() {
          _isBusy = false;
          _joinCode = null;
        });
      }
    }
  }

  Future<void> _createNew() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.createNew),
        content: Text(l10n.createNewConfirmation),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.createNew)),
        ],
      ),
    );
    if (!(confirmed ?? false) || !mounted) return;
    await _run((isCurrent) async {
      final credentials = await _accountService.createUser(_baseUrl);
      if (isCurrent()) await _finish(credentials);
    });
  }

  /// Lets the user choose whether to join via another device or via the email address of the account
  Future<void> _joinExisting() async {
    final method = await showDialog<_JoinMethod>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.joinMethod),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _ActionTile(
                icon: Icons.devices,
                title: l10n.joinViaDevice,
                description: l10n.joinViaDeviceDescription,
                onTap: () => Navigator.pop(context, _JoinMethod.device),
              ),
              const SizedBox(height: 8),
              _ActionTile(
                icon: Icons.email_outlined,
                title: l10n.joinViaEmail,
                description: l10n.joinViaEmailDescription,
                onTap: () => Navigator.pop(context, _JoinMethod.email),
              ),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel))],
        );
      },
    );
    if (!mounted) return;
    switch (method) {
      case _JoinMethod.device:
        await _joinViaDevice();
      case _JoinMethod.email:
        final email = await showDialog<String>(context: context, builder: (_) => const _EmailDialog());
        if (email != null && mounted) await _joinViaEmail(email);
      case null:
        break;
    }
  }

  /// Lets the server send a join code to [email], which the user then has to enter. A wrong code can be corrected.
  Future<void> _joinViaEmail(String email) => _run((isCurrent) async {
    final baseUrl = _baseUrl;
    final joinSecret = await _accountService.requestJoinByEmail(baseUrl, email);
    _pendingJoin = (baseUrl: baseUrl, joinSecret: joinSecret);
    String? error;
    while (true) {
      // isCurrent() includes mounted, which the analyzer does not detect
      if (!mounted || !isCurrent()) return _rejectPendingJoin();
      final joinCode = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) {
          final l10n = AppLocalizations.of(context)!;
          return JoinCodeDialog(
            title: l10n.joinSync,
            confirmLabel: l10n.connect,
            description: l10n.joinEmailCodeInstructions(email),
            errorText: error,
          );
        },
      );
      if (joinCode == null || !isCurrent()) return _rejectPendingJoin();
      try {
        final credentials = await _accountService.approveJoinByEmail(baseUrl, joinSecret, joinCode);
        _pendingJoin = null;
        if (isCurrent()) await _finish(credentials);
        return;
      }
      catch (e) {
        error = e.toString();
      }
      finally {
        _pendingJoin = null;
      }
    }
  });

  /// Shows a join code and polls until the existing device approved the request. Then the user has to confirm the
  /// existing device before the request is accepted.
  Future<void> _joinViaDevice() => _run((isCurrent) async {
    final baseUrl = _baseUrl;
    final request = await _accountService.requestJoin(baseUrl);
    _pendingJoin = (baseUrl: baseUrl, joinSecret: request.joinSecret);
    if (!isCurrent()) return _rejectPendingJoin();
    setState(() => _joinCode = request.joinCode);

    String? existingDescription;
    while (existingDescription == null) {
      await Future.delayed(joinStatusPollInterval);
      if (!isCurrent()) return;
      existingDescription = await _accountService.getJoinStatus(baseUrl, request.joinSecret);
    }
    if (!isCurrent()) return;

    final confirmed = await _confirmExistingDevice(existingDescription);
    if (!isCurrent()) return;
    if (confirmed) {
      _pendingJoin = null;
      await _finish(await _accountService.acceptJoin(baseUrl, request.joinSecret));
    } else {
      await _rejectPendingJoin();
    }
  });

  Future<bool> _confirmExistingDevice(String existingDescription) async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.joinSync),
          content: Text(l10n.joinConfirmation(existingDescription)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.deny)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.allow)),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  /// Rejects the pending join request (if any) on the server. Errors are ignored since the request expires anyway.
  Future<void> _rejectPendingJoin() async {
    final pendingJoin = _pendingJoin;
    _pendingJoin = null;
    if (pendingJoin != null) {
      try {
        await _accountService.rejectJoin(pendingJoin.baseUrl, pendingJoin.joinSecret);
      } catch (_) {}
    }
  }

  void _cancelJoin() {
    _rejectPendingJoin();
    setState(() {
      _attempt++;
      _isBusy = false;
      _joinCode = null;
    });
  }

  /// Sends the email address to the server if it was changed
  Future<void> _saveEmail() async {
    final state = _syncState;
    final email = _emailController.text.trim();
    if (state == null || !state.hasCredentials || _isSavingEmail || email == (state.email ?? '')) return;
    setState(() {
      _isSavingEmail = true;
      _emailError = null;
    });
    try {
      await _accountService.saveEmail(state, email);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.syncEmailSaved)));
      await _loadSyncState();
    } catch (e) {
      if (mounted) setState(() => _emailError = errorMessage(e));
    } finally {
      if (mounted) setState(() => _isSavingEmail = false);
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context)!;
        return AlertDialog(
          title: Text(l10n.disconnectSync),
          content: Text(l10n.disconnectSyncConfirmation),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.disconnect)),
          ],
        );
      },
    );
    if (confirmed != true) return;
    _syncService.cancelScheduledSync();
    final sessionDeleted = await _accountService.disconnect();
    if (!mounted) return;
    final l10n = AppLocalizations.of(context)!;
    if (sessionDeleted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(l10n.syncDisconnected)));
    } else {
      // Not awaited so the screen already shows the disconnected state behind the dialog
      showErrorDialog(context, l10n.syncDisconnectedSessionNotDeleted);
    }
    await _loadSyncState();
  }

  Future<void> _openBuyCloud() async {
    await context.push(ShopScreen.location(PurchaseOption.cloud));
    await _loadSyncState();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    final showsSetUp = _isLoaded && !_isSetUp;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isSetUp ? l10n.sync : l10n.setUpSync),
        bottom: showsSetUp
            ? TabBar(
                controller: _targetTabController,
                tabs: [
                  Tab(icon: const Icon(Icons.cloud_outlined), text: l10n.cloudSync),
                  Tab(icon: const Icon(Icons.dns_outlined), text: l10n.selfHosted),
                ],
              )
            : null,
      ),
      body: !_isLoaded
          ? const Center(child: CircularProgressIndicator())
          : showsSetUp
              ? TabBarView(
                  controller: _targetTabController,
                  children: [
                    for (final target in _SyncTarget.values)
                      SingleChildScrollView(
                        padding: const EdgeInsets.all(16.0),
                        child: _buildSetUp(context, target),
                      ),
                  ],
                )
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16.0),
                  child: _buildConnected(context),
                ),
    );
  }

  /// Shown when sync is already set up
  Widget _buildConnected(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final state = _syncState!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.cloudSync) ...[
          CloudPaymentCard(
            payment: state.payment ?? const CloudPaymentState(),
            onUnlock: _openBuyCloud,
            onActivatePurchase: _hasAccountPurchase && !_isBusy ? _activatePurchase : null,
          ),
          const SizedBox(height: 16),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(state.cloudSync ? Icons.cloud_done : Icons.dns, color: Colors.green),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        state.cloudSync ? l10n.cloudSync : l10n.serverSyncWithUrl(state.url),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _emailController,
                  focusNode: _emailFocusNode,
                  enabled: !_isSavingEmail,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _saveEmail(),
                  decoration: InputDecoration(
                    labelText: l10n.syncEmail,
                    helperText: l10n.syncEmailDescription,
                    helperMaxLines: 3,
                    errorText: _emailError,
                    border: const OutlineInputBorder(),
                    prefixIcon: const Icon(Icons.email_outlined),
                    suffixIcon: _isSavingEmail
                        ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                        : IconButton(
                      icon: const Icon(Icons.save_outlined),
                      tooltip: l10n.save,
                      onPressed: _saveEmail,
                    ),
                  ),
                ),
              ],
            )
          ),
        ),
        const SizedBox(height: 16),
        ConnectedDevicesCard(syncState: _syncState!),
        const SizedBox(height: 16),
        ProFeature(child: CalDavSettingsCard(syncState: _syncState!)),
        const SizedBox(height: 32),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: _disconnect,
              style: FilledButton.styleFrom(backgroundColor: theme.colorScheme.error),
              icon: const Icon(Icons.link_off),
              label: Text(l10n.disconnectSync),
            ),
          ],
        )
      ],
    );
  }

  /// Shown when sync is not set up yet, on the tab of [target]
  Widget _buildSetUp(BuildContext context, _SyncTarget target) {
    final l10n = AppLocalizations.of(context)!;
    final canStart = !_isBusy && (target == _SyncTarget.cloud || _domainController.text.trim().isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _deviceNameController,
          enabled: !_isBusy,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: l10n.deviceName,
            helperText: l10n.deviceNameDescription,
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.devices),
          ),
        ),
        const SizedBox(height: 24),
        if (target == _SyncTarget.selfHosted) ...[
          TextField(
            controller: _domainController,
            enabled: !_isBusy,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: l10n.domainName,
              hintText: 'sync.example.com',
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.language),
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (_joinCode != null)
          _JoinCodeCard(joinCode: _joinCode!, onCancel: _cancelJoin)
        else ...[
          _ActionTile(
            icon: Icons.devices,
            title: l10n.joinExisting,
            description: l10n.joinExistingDescription,
            onTap: canStart ? _joinExisting : null,
          ),
          const SizedBox(height: 8),
          _ActionTile(
            icon: Icons.add_circle_outline,
            title: l10n.createNew,
            description: l10n.createNewDescription,
            onTap: canStart ? _createNew : null,
          ),
          if (_isBusy)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
        ],
      ],
    );
  }
}

/// Tells the user that sync was set up and what can be done with it
class _SetUpSuccessDialog extends StatelessWidget {
  /// Whether the cloud server is used, which is only free during the trial
  final bool cloudSync;

  const _SetUpSuccessDialog({required this.cloudSync});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      icon: const Icon(Icons.cloud_done, color: Colors.green),
      title: Text(l10n.syncSetUpSuccessTitle),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (icon, text) in [
            (Icons.groups_outlined, l10n.syncSetUpSuccessTeams),
            (Icons.devices, l10n.syncSetUpSuccessDevices),
            (Icons.calendar_month_outlined, l10n.syncSetUpSuccessCalendars),
            (Icons.email_outlined, l10n.syncSetUpSuccessEmail),
            if (cloudSync) (Icons.info_outline, l10n.syncSetUpSuccessCloudTrial),
          ]) ...[
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 16),
                Expanded(child: Text(text)),
              ],
            ),
          ],
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.ok))],
    );
  }
}

/// Asks for the email address of the sync account. Returns null when cancelled
class _EmailDialog extends StatefulWidget {
  const _EmailDialog();

  @override
  State<_EmailDialog> createState() => _EmailDialogState();
}

class _EmailDialogState extends State<_EmailDialog> {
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

  /// Only a basic check, the server validates the address
  bool get _isValid => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_controller.text.trim());

  void _submit() {
    if (_isValid) Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.joinViaEmail),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        decoration: InputDecoration(labelText: l10n.email, prefixIcon: const Icon(Icons.email_outlined)),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: _isValid ? _submit : null, child: Text(l10n.sendCode)),
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback? onTap;

  const _ActionTile({required this.icon, required this.title, required this.description, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        enabled: onTap != null,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}

/// Shows [joinCode] that has to be entered on another device while waiting for its confirmation
class _JoinCodeCard extends StatelessWidget {
  final String joinCode;
  final VoidCallback onCancel;

  const _JoinCodeCard({required this.joinCode, required this.onCancel});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            SelectableText(
              joinCode,
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 8,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(l10n.joinCodeInstructions, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 12),
                Text(l10n.waitingForConfirmation, style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor)),
              ],
            ),
            const SizedBox(height: 16),
            TextButton(onPressed: onCancel, child: Text(l10n.cancel)),
          ],
        ),
      ),
    );
  }
}
