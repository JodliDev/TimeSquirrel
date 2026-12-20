import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen_l10n/app_localizations.dart';
import '../providers/sync_service_provider.dart';
import '../services/sync_service.dart';

/// How long a finished sync stays visible
const syncSuccessDisplayDuration = Duration(seconds: 3);
const syncErrorDisplayDuration = Duration(minutes: 1);

/// Small notice that shows a running sync and its result.
/// Errors can be dismissed early by tapping on them.
class SyncIndicator extends ConsumerStatefulWidget {
  const SyncIndicator({super.key});

  @override
  ConsumerState<SyncIndicator> createState() => _SyncIndicatorState();
}

class _SyncIndicatorState extends ConsumerState<SyncIndicator> {
  SyncStatus? _status;

  /// To ensure animating widgets can have different keys
  int _statusId = 0;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // A sync that finished before this widget existed is not relevant anymore
    final status = ref.read(syncStatusProvider).value;
    if (status?.type == SyncStatusType.syncing) {
      _status = status;
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _show(SyncStatus status) {
    _hideTimer?.cancel();
    final displayDuration = switch (status.type) {
      SyncStatusType.syncing => null,
      SyncStatusType.success => syncSuccessDisplayDuration,
      SyncStatusType.failed => syncErrorDisplayDuration,
    };
    if (displayDuration != null) {
      _hideTimer = Timer(displayDuration, _hide);
    }
    setState(() {
      if (!identical(status, _status)) _statusId++;
      _status = status;
    });
  }

  void _hide() {
    _hideTimer?.cancel();
    if (mounted) {
      setState(() => _status = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(syncStatusProvider, (_, next) {
      final status = next.value;
      if (status != null) {
        _show(status);
      }
    });

    final status = _status;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: status == null
          ? const SizedBox.shrink()
          : _SyncIndicatorContent(
              key: ValueKey(_statusId),
              status: status,
              onTap: status.type == SyncStatusType.failed ? _hide : null,
            ),
    );
  }
}

class _SyncIndicatorContent extends StatelessWidget {
  final SyncStatus status;
  final VoidCallback? onTap;

  const _SyncIndicatorContent({super.key, required this.status, this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    const iconSize = 16.0;

    final (Widget icon, String label, Color? textColor) = switch (status.type) {
      SyncStatusType.syncing => (
          const SizedBox.square(dimension: iconSize, child: CircularProgressIndicator(strokeWidth: 2)),
          l10n.syncing,
          null,
        ),
      SyncStatusType.success => (
          Icon(Icons.check_circle, size: iconSize, color: Colors.green),
          l10n.synced,
          null,
        ),
      SyncStatusType.failed => (
          Icon(Icons.error, size: iconSize, color: colorScheme.error),
          status.message ?? l10n.syncFailed,
          colorScheme.error,
        ),
    };

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Material(
        elevation: 2,
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                icon,
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: textColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
