import 'package:material_ui/material_ui.dart';

import '../database/database.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../services/sync_service.dart';
import 'shop_widget.dart';

typedef TransferDomains = ({String oldDomain, String newDomain});

/// Asks for the old and the new domain of a self hosted server whose purchases should be moved (see
/// `SyncService.transferDomain`). Both fields start with [currentDomain], so only one of them has to be changed.
/// Returns the domains in the format of the app user ids (see [syncDomainOf]).
class TransferDomainDialog extends StatefulWidget {
  final String currentDomain;

  const TransferDomainDialog({super.key, required this.currentDomain});

  /// Turns the input (a domain or a url) into the domain of the app user ids
  static String normalize(String input) => syncDomainOf(serverUrlFromDomain(input));

  @override
  State<TransferDomainDialog> createState() => _TransferDomainDialogState();
}

class _TransferDomainDialogState extends State<TransferDomainDialog> {
  late final _oldController = TextEditingController(text: widget.currentDomain);
  late final _newController = TextEditingController(text: widget.currentDomain);
  String? _error;

  @override
  void dispose() {
    _oldController.dispose();
    _newController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final l10n = AppLocalizations.of(context)!;
    final oldText = _oldController.text.trim();
    final newText = _newController.text.trim();
    if (oldText.isEmpty || newText.isEmpty) {
      setState(() => _error = l10n.errorInvalidDomain);
      return;
    }
    final oldDomain = TransferDomainDialog.normalize(oldText);
    final newDomain = TransferDomainDialog.normalize(newText);
    if (oldDomain == newDomain) {
      setState(() => _error = l10n.errorSameDomain);
      return;
    }
    setState(() => _error = null);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDomainDialog(domain: newDomain),
    );
    if (!(confirmed ?? false) || !mounted) return;
    Navigator.pop<TransferDomains>(context, (oldDomain: oldDomain, newDomain: newDomain));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.shopTransferDomainTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShopNote(icon: Icons.warning_amber_outlined, text: l10n.shopTransferDomainNotice),
          const SizedBox(height: 16),
          Text(l10n.shopTransferDomainDescription),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('transferDomainOld'),
            controller: _oldController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: l10n.shopTransferDomainOld),
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('transferDomainNew'),
            controller: _newController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: l10n.shopTransferDomainNew, errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        TextButton(onPressed: _submit, child: Text(l10n.shopTransferDomainConfirm)),
      ],
    );
  }
}

/// Asks whether [domain] (the new domain of the purchases) is correct, since a wrong domain makes them unusable.
/// Returns true if it is.
class _ConfirmDomainDialog extends StatelessWidget {
  final String domain;

  const _ConfirmDomainDialog({required this.domain});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.shopTransferDomainConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.shopTransferDomainConfirmDescription),
          const SizedBox(height: 16),
          CopyableTextRow(text: domain),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.shopTransferDomainConfirmBack)),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.shopTransferDomainConfirm)),
      ],
    );
  }
}
