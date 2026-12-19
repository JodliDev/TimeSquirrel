import '../database/database.dart';
import 'purchase_service.dart';
import 'server_client.dart';

/// The purchase ids (app user ids) of the sync account and its team on the server: the own one can be applied to
/// the account or team, and the ones the account and team lend this client (see [PurchaseSource]) are loaded after
/// syncs (see [updateBorrowedPurchaseIds]) and removed when the account or team is left.
class PurchaseIdService {
  final AppDatabase db;
  final ServerClient server;

  /// Stores the borrowed app user ids
  final PurchaseService purchaseService;

  /// Called whenever the borrowed app user ids changed, so that the Pro state is checked again
  final void Function()? onPurchaseIdsChanged;

  PurchaseIdService({required this.db, required this.server, required this.purchaseService, this.onPurchaseIdsChanged});

  /// The purchase ids of the account of [state] and of its team (see [PurchaseSource])
  Future<({String? user, String? team})> getPurchaseIds(SyncState state) async {
    final response = await server.sendAuthenticated(state, '/api/user/getPurchaseIds');
    return response is Map
        ? (user: response['user'] as String?, team: response['team'] as String?)
        : (user: null, team: null);
  }

  /// Loads the borrowed app user ids (see [getPurchaseIds]) if [purchaseIdVersion] (see `Session.purchaseIdVersion`
  /// of the server) changed since they were loaded. Skipped while the own app user id unlocks Pro, since they are
  /// not needed then. Null [purchaseIdVersion]s (of older servers) are ignored.
  Future<void> updateBorrowedPurchaseIds(SyncState state, int? purchaseIdVersion) async {
    if (purchaseIdVersion == null || await purchaseService.hasOwnPro()) {
      return;
    }
    if (await db.settingsDao.loadInt(SettingsKey.purchaseIdVersion) == purchaseIdVersion) {
      return;
    }
    final purchaseIds = await getPurchaseIds(state);
    final changed = await purchaseService.saveBorrowedAppUserIds(user: purchaseIds.user, team: purchaseIds.team);
    await db.settingsDao.saveInt(SettingsKey.purchaseIdVersion, purchaseIdVersion);
    if (changed) {
      onPurchaseIdsChanged?.call();
    }
  }

  /// Removes the app user ids that the team (and the sync account if [includingUser]) lent this client, e.g. after
  /// leaving them. They are loaded again with the next sync.
  Future<void> removeBorrowedPurchaseIds({required bool includingUser}) async {
    final changed = await purchaseService.removeBorrowedAppUserIds(user: includingUser, team: true);
    await db.settingsDao.saveInt(SettingsKey.purchaseIdVersion, null);
    if (changed) {
      onPurchaseIdsChanged?.call();
    }
  }

  /// Applies the subscription of [purchaseId] (the own app user id, bought in [shop], see `revenueCatShop`) to the
  /// account of [state]. It is removed from any other account. The cloud server checks the subscription right away:
  /// the payment state it reports is saved. Cloud accounts should sync afterward, to find out whether they are unlocked.
  Future<void> setPurchaseId(SyncState state, String purchaseId, String shop) async {
    final response = await server.sendAuthenticated(state, '/api/user/setPurchaseId', {'purchaseId': purchaseId, 'shop': shop});
    if (!state.cloudSync || response is! Map) {
      return;
    }
    final demoExpiresDate = (response['demoExpiresDate'] as num?)?.toInt() ?? 0;
    final payment = CloudPaymentState(
      demoExpiresDate: demoExpiresDate == 0 ? null : DateTime.fromMillisecondsSinceEpoch(demoExpiresDate),
      // Whether the account is still locked is only known after the next sync
      paymentExpired: state.payment?.paymentExpired ?? false,
    );
    await db.syncStates.saveCloudPaymentState(payment);
  }

  /// Applies the team subscription of [purchaseId] (the own app user id, bought in [shop], see `revenueCatShop`) to the
  /// team of [state] (admins only). The cloud server checks the subscription right away. Returns whether the cloud server
  /// found an active team subscription, null for self hosted servers. A locked account should sync if it was found,
  /// since the subscription unlocks the cloud sync of all members.
  Future<bool?> setTeamPurchaseId(SyncState state, String purchaseId, String shop) async {
    final response = await server.sendAuthenticated(state, '/api/team/setPurchaseId', {'purchaseId': purchaseId, 'shop': shop});
    if (response is! Map) {
      return null;
    }
    return response['hasTeamPayment'] == true;
  }
}
