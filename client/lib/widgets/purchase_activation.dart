import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../constants.dart';
import '../database/sync_state/sync_states.dart';
import '../database/team_state/team_states.dart';
import '../l10n/gen_l10n/app_localizations.dart';
import '../methods.dart';
import '../providers/pro_provider.dart';
import '../providers/server_services_provider.dart';
import '../providers/sync_service_provider.dart';
import '../providers/team_info_provider.dart';
import '../purchases/purchase_values.dart';
import 'error_dialog.dart';

/// Where the purchases of the own app user id can be used besides this device (see [PurchaseSource])
typedef OwnPurchaseUse = ({
  /// The own app user id
  String appUserId,

  /// Whether it has a subscription that the sync account can use (pro_sync or cloud_sync)
  bool forAccount,

  /// Whether it has a team subscription
  bool forTeam,
});

/// The active entitlements of the own app user id that the sync account or the team can use.
/// Null if there are none or they could not be loaded.
Future<OwnPurchaseUse?> loadOwnPurchaseUse(WidgetRef ref) async {
  final purchaseService = ref.read(purchaseServiceProvider);
  if (!purchaseService.purchasesSupported) {
    return null;
  }
  try {
    final entitlements = await purchaseService.loadEntitlements(PurchaseSource.own);
    final identifiers = entitlements.map((entitlement) => entitlement.identifier).toSet();
    final forAccount = identifiers.contains(revenueCatEntitlementProSync) || identifiers.contains(revenueCatEntitlementCloudSync);
    final forTeam = identifiers.contains(revenueCatEntitlementProTeamUnlimited) || identifiers.contains(revenueCatEntitlementProTeam5);
    if (!forAccount && !forTeam) {
      return null;
    }
    return (appUserId: await purchaseService.getOwnAppUserId(), forAccount: forAccount, forTeam: forTeam);
  } catch (_) {
    return null;
  }
}

/// Offers to let the sync account (and the team, if [includeTeam] and the user is a team admin) use the subscriptions
/// of the own app user id, e.g. after they were bought or restored, or after joining a sync account.
/// Does nothing if sync is not set up or the account or team uses the own app user id already.
Future<void> offerPurchaseActivation(BuildContext context, WidgetRef ref, {bool includeTeam = true}) async {
  final syncService = ref.read(syncServiceProvider);
  final state = await syncService.getSyncState();
  if (state == null || !state.hasCredentials) {
    return;
  }
  final use = await loadOwnPurchaseUse(ref);
  if (use == null) {
    return;
  }
  final isTeamAdmin = includeTeam && (await syncService.db.teamStates.getTeamState()).isAdmin;
  if (!use.forAccount && (!use.forTeam || !isTeamAdmin)) {
    return;
  }

  if (use.forAccount && context.mounted) {
    await activateForAccount(context, ref, state, use.appUserId);
  }
  if (use.forTeam && isTeamAdmin && context.mounted) {
    await activateForTeam(context, ref, state, use.appUserId);
  }
}

/// Asks whether the sync account of [state] should use the subscription of [appUserId] and sets it on the server.
/// Returns whether it was set.
Future<bool> activateForAccount(BuildContext context, WidgetRef ref, SyncState state, String appUserId) async {
  final l10n = AppLocalizations.of(context)!;
  if (!await _confirm(context, l10n.purchaseActivateAccountTitle, l10n.purchaseActivateAccountMessage) || !context.mounted) {
    return false;
  }
  final purchaseService = ref.read(purchaseServiceProvider);
  return _run(
    context,
    () async {
      await ref.read(purchaseIdServiceProvider).setPurchaseId(state, appUserId, purchaseService.shop);
      if (state.cloudSync) {
        // Finds out whether the account is unlocked. E.g. the sync that was started after connecting the account may
        // still be running
        await ref.read(syncServiceProvider).syncAfterCurrent();
      }
    },
    (_) => l10n.purchaseActivatedAccount,
  );
}

/// Asks whether the team of [state] should use the team subscription of [appUserId] and sets it on the server
/// (admins only). Returns whether it was set.
Future<bool> activateForTeam(BuildContext context, WidgetRef ref, SyncState state, String appUserId) async {
  final l10n = AppLocalizations.of(context)!;
  if (!await _confirm(context, l10n.purchaseActivateTeamTitle, l10n.purchaseActivateTeamMessage) || !context.mounted) {
    return false;
  }
  final purchaseService = ref.read(purchaseServiceProvider);
  return _run(
    context,
    () async {
      final hasTeamPayment = await ref.read(purchaseIdServiceProvider).setTeamPurchaseId(state, appUserId, purchaseService.shop);
      if (hasTeamPayment == true && (state.payment?.paymentExpired ?? false)) {
        // The team subscription unlocks the cloud sync of all members
        await ref.read(syncServiceProvider).syncAfterCurrent();
      }
      // The team might have more members than the team subscription allows (see TeamInfo.memberLimit)
      final info = hasTeamPayment == false
          ? await ref.read(teamInfoProvider.notifier).reload().then<TeamInfo?>((info) => info, onError: (_) => null)
          : null;
      return (hasTeamPayment: hasTeamPayment, info: info);
    },
    (_) => l10n.purchaseActivatedTeam,
    // False if the cloud server did not find the team subscription (yet) or the team has too many members for it
    warning: (result) {
      if (result.hasTeamPayment != false) {
        return null;
      }
      final info = result.info;
      if (info?.memberLimit != null && info!.members.length > info.memberLimit!) {
        return l10n.teamPaymentTooManyMembers(info.members.length, info.memberLimit!);
      }
      return l10n.cloudPaymentNotConfirmed;
    },
  );
}

Future<bool> _confirm(BuildContext context, String title, String message) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.purchaseActivateLater)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.purchaseActivate)),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// Runs [request] and shows [successMessage] of its result in a snack bar. Its error, or the [warning] of its result
/// if there is one, is shown in a dialog instead.
Future<bool> _run<T>(
  BuildContext context,
  Future<T> Function() request,
  String Function(T result) successMessage, {
  String? Function(T result)? warning,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final T result;
  try {
    result = await request();
  } catch (e) {
    if (context.mounted) await showErrorDialog(context, errorMessage(e));
    return false;
  }
  final warningMessage = warning?.call(result);
  if (warningMessage != null) {
    if (context.mounted) await showErrorDialog(context, warningMessage);
  } else {
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(successMessage(result))));
  }
  return true;
}
