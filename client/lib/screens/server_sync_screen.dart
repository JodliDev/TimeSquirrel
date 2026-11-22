import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../constants.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/sync_service_provider.dart';
import '../services/sync_service.dart';

enum _SyncTarget { cloud, selfHosted }

/// How often the new device checks whether its join request was approved
const joinStatusPollInterval = Duration(seconds: 3);

/// Sets up sync with the cloud server or a self hosted server, either by creating a new account
/// or by joining the account of another device via a join code.
class ServerSyncScreen extends ConsumerStatefulWidget {
  const ServerSyncScreen({super.key});

  @override
  ConsumerState<ServerSyncScreen> createState() => _ServerSyncScreenState();
}

class _ServerSyncScreenState extends ConsumerState<ServerSyncScreen> {
  final _domainController = TextEditingController();
  _SyncTarget _target = cloudUrl.isEmpty ? _SyncTarget.selfHosted : _SyncTarget.cloud;
  bool _isBusy = false;
  int? _joinCode;
  String? _error;

  /// Incremented when a request is started or cancelled, so that the result of a cancelled request is ignored
  int _attempt = 0;

  /// Join request that was neither accepted nor rejected yet
  ({String baseUrl, String joinSecret})? _pendingJoin;

  late final SyncService _syncService;

  @override
  void initState() {
    super.initState();
    _syncService = ref.read(syncServiceProvider);
    _domainController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _attempt++;
    _rejectPendingJoin();
    _domainController.dispose();
    super.dispose();
  }

  bool get _cloudSync => _target == _SyncTarget.cloud;

  String get _baseUrl => _cloudSync ? cloudUrl : serverUrlFromDomain(_domainController.text);

  bool get _canStart => !_isBusy && (_cloudSync || _domainController.text.trim().isNotEmpty);

  Future<void> _finish(SyncCredentials credentials) async {
    await _syncService.saveCredentials(credentials, url: _cloudSync ? null : _baseUrl, cloudSync: _cloudSync);
    _syncService.sync();
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context)!.syncSetUpSuccess)));
      context.pop();
    }
  }

  /// Runs [action] as new attempt. Errors and the end of the attempt are ignored once it was cancelled.
  Future<void> _run(Future<void> Function(bool Function() isCurrent) action) async {
    final attempt = ++_attempt;
    bool isCurrent() => mounted && attempt == _attempt;
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      await action(isCurrent);
    } catch (e) {
      if (isCurrent()) {
        setState(() => _error = errorMessage(e));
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

  Future<void> _createNew() => _run((isCurrent) async {
        final credentials = await _syncService.createUser(_baseUrl);
        if (isCurrent()) await _finish(credentials);
      });

  /// Shows a join code and polls until the existing device approved the request. Then the user has to confirm the
  /// existing device before the request is accepted.
  Future<void> _joinExisting() => _run((isCurrent) async {
        final baseUrl = _baseUrl;
        final request = await _syncService.requestJoin(baseUrl);
        _pendingJoin = (baseUrl: baseUrl, joinSecret: request.joinSecret);
        if (!isCurrent()) return _rejectPendingJoin();
        setState(() => _joinCode = request.joinCode);

        String? existingDescription;
        while (existingDescription == null) {
          await Future.delayed(joinStatusPollInterval);
          if (!isCurrent()) return;
          existingDescription = await _syncService.getJoinStatus(baseUrl, request.joinSecret);
        }
        if (!isCurrent()) return;

        final confirmed = await _confirmExistingDevice(existingDescription);
        if (!isCurrent()) return;
        if (confirmed) {
          _pendingJoin = null;
          await _finish(await _syncService.acceptJoin(baseUrl, request.joinSecret));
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
        await _syncService.rejectJoin(pendingJoin.baseUrl, pendingJoin.joinSecret);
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.setUpSync)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.syncLocation, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            SegmentedButton<_SyncTarget>(
              segments: [
                ButtonSegment(
                  value: _SyncTarget.cloud,
                  label: Text(l10n.cloudSync),
                  icon: const Icon(Icons.cloud_outlined),
                  enabled: cloudUrl.isNotEmpty,
                ),
                ButtonSegment(
                  value: _SyncTarget.selfHosted,
                  label: Text(l10n.selfHosted),
                  icon: const Icon(Icons.dns_outlined),
                ),
              ],
              selected: {_target},
              onSelectionChanged: _isBusy ? null : (selection) => setState(() => _target = selection.first),
            ),
            if (!_cloudSync) ...[
              const SizedBox(height: 16),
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
            ],
            const SizedBox(height: 24),
            if (_joinCode != null)
              _JoinCodeCard(joinCode: _joinCode!, onCancel: _cancelJoin)
            else ...[
              _ActionTile(
                icon: Icons.devices,
                title: l10n.joinExisting,
                description: l10n.joinExistingDescription,
                onTap: _canStart ? _joinExisting : null,
              ),
              const SizedBox(height: 8),
              _ActionTile(
                icon: Icons.add_circle_outline,
                title: l10n.createNew,
                description: l10n.createNewDescription,
                onTap: _canStart ? _createNew : null,
              ),
              if (_isBusy)
                const Padding(
                  padding: EdgeInsets.only(top: 16),
                  child: Center(child: CircularProgressIndicator()),
                ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
          ],
        ),
      ),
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
  final int joinCode;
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
              joinCode.toString(),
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
