import 'package:clock/clock.dart';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/database/settings/settings_dao.dart';
import 'package:time_squirrel_client/purchases/purchase_info.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';
import 'package:time_squirrel_client/purchases/revenue_cat_api.dart';
import 'package:time_squirrel_client/purchases/sdk_purchase_service.dart';
import 'package:url_launcher/url_launcher.dart';

PurchaseService createPurchaseService(SettingsDao settingsDao) {
  if (revenueCatApiKey.isEmpty) {
    return UnavailablePurchaseService(settingsDao);
  }
  if (usePurchaseSdk) {
    return createSdkPurchaseService(settingsDao, !kIsWeb);
  }
  return WebLinkPurchaseService(settingsDao);
}

/// Purchases and the Pro state. All purchases are made with the own app user id, the sync account and the team can
/// lend theirs (see [PurchaseInfo]).
abstract class PurchaseService {
  final SettingsDao settingsDao;
  final RevenueCatApi revenueCatApi;

  /// Makes sure that concurrent calls of [getOwnAppUserId] do not create different app user ids
  Future<String>? _ownAppUserIdCreation;

  /// The last change of the [PurchaseInfo] of each [SettingsDao] (see [_updatePurchaseInfo]). Shared by all
  /// instances of the same database, since they store the same setting
  static final _lastUpdates = Expando<Future<void>>();

  bool get canRestore => false;
  bool get showsPrices => false;
  bool get purchasesSupported => true;
  String get shop => revenueCatShop;

  PurchaseService(this.settingsDao, {RevenueCatApi? revenueCatApi})
      : revenueCatApi = revenueCatApi ?? RevenueCatApi(revenueCatApiKey);

  /// Whether Pro is unlocked by the own app user id or one of the borrowed ones, in this order (see [PurchaseSource]).
  /// An app user id is only loaded from RevenueCat again if its subscription expired, or if the team has more members
  /// ([teamMemberCount], null if unknown) than its team subscription allows (see [PurchaseSlot.memberLimit]).
  /// App user ids without entitlements are skipped.
  Future<bool> checkProState({int? teamMemberCount}) async {
    final purchaseInfo = await loadPurchaseInfo();
    for (final source in PurchaseSource.values) {
      final slot = purchaseInfo.slot(source);
      if (slot.appUserId == null || slot.expiryDate == null) {
        continue;
      }
      if (slot.isActive && !(source == PurchaseSource.team && slot.exceedsMemberLimit(teamMemberCount))) {
        return true;
      }
      try {
        if ((await loadEntitlements(source, teamMemberCount: teamMemberCount)).isNotEmpty) {
          return true;
        }
      } catch (_) {
        // Offline
      }
    }
    return false;
  }

  @protected
  Future<PurchaseInfo> loadPurchaseInfo() async {
    final purchaseInfoString = await settingsDao.loadEncryptedString(SettingsKey.purchaseInfo) ?? '{}';
    return PurchaseInfo.fromJson(purchaseInfoString);
  }

  /// Loads the [PurchaseInfo], lets [update] change it and saves it if [update] returns true. Changes run one after
  /// another, so that none of them is overwritten by a change that loaded the [PurchaseInfo] before it was saved.
  /// [update] must not wait for anything else (e.g. RevenueCat), since all other changes wait for it.
  Future<bool> _updatePurchaseInfo(bool Function(PurchaseInfo purchaseInfo) update) {
    final result = (_lastUpdates[settingsDao] ?? Future.value()).then((_) async {
      final purchaseInfo = await loadPurchaseInfo();
      final changed = update(purchaseInfo);
      if (changed) {
        await settingsDao.saveEncryptedString(SettingsKey.purchaseInfo, purchaseInfo.toJsonString());
      }
      return changed;
    });
    _lastUpdates[settingsDao] = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Loads the entitlements of the app user id of [source] from RevenueCat (only the ones that count for [source]),
  /// saves their expiry (see [PurchaseSlot.expiryDate]) and returns the active ones. Empty if [source] has no app user id.
  /// Team subscriptions of the team source that allow fewer members than [teamMemberCount] are left out of the result
  /// (see [memberLimitOf]), but not of the saved expiry; all count if the number of members is not known.
  /// Throws if the entitlements could not be loaded (e.g. offline).
  Future<List<Entitlement>> loadEntitlements(PurchaseSource source, {int? teamMemberCount}) async {
    final appUserId = (await loadPurchaseInfo()).slot(source).appUserId;
    if (appUserId == null) {
      return [];
    }
    final entitlements = await revenueCatApi.loadSubscriptions(appUserId, source.countedEntitlements(appUserId));
    await _updatePurchaseInfo((purchaseInfo) {
      final slot = purchaseInfo.slot(source);
      // E.g. the borrowed app user id was removed after leaving the team while its entitlements were loaded
      if (slot.appUserId != appUserId) {
        return false;
      }
      slot
        ..expiryDate = _expiryDate(entitlements)
        ..memberLimit = _memberLimit(entitlements);
      return true;
    });
    // The member limit is applied here instead of before saving, so the saved expiry counts again once the team is
    // small enough (see checkProState)
    return entitlements.where((entitlement) {
      if (!entitlement.isActive) {
        return false;
      }
      final limit = source == PurchaseSource.team ? memberLimitOf(entitlement.identifier) : null;
      return limit == null || teamMemberCount == null || teamMemberCount <= limit;
    }).toList();
  }

  /// The most team members that the active [entitlements] unlock Pro for (see [PurchaseSlot.memberLimit])
  static int? _memberLimit(List<Entitlement> entitlements) {
    final limits = entitlements.where((entitlement) => entitlement.isActive).map((e) => memberLimitOf(e.identifier));
    if (limits.isEmpty || limits.contains(null)) {
      return null;
    }
    return limits.nonNulls.reduce(max);
  }

  /// The latest expiry of [entitlements] in milliseconds (see [PurchaseSlot.expiryDate])
  static int? _expiryDate(List<Entitlement> entitlements) {
    if (entitlements.isEmpty) {
      return null;
    }
    return entitlements
        .map((entitlement) => entitlement.expiry ?? clock.now().add(lifetimeDuration))
        .reduce((a, b) => a.isAfter(b) ? a : b)
        .millisecondsSinceEpoch;
  }

  /// The active entitlements of each source (see [loadEntitlements]). Throws if the own ones could not be loaded,
  /// borrowed ones that could not be loaded are left out. See [loadEntitlements] for [teamMemberCount].
  Future<Map<PurchaseSource, List<Entitlement>>> loadActiveEntitlements({int? teamMemberCount}) async {
    final own = await loadEntitlements(PurchaseSource.own);
    Future<List<Entitlement>> borrowed(PurchaseSource source) async {
      try {
        return await loadEntitlements(source, teamMemberCount: teamMemberCount);
      } catch (_) {
        return [];
      }
    }

    final (user, team) = await (borrowed(PurchaseSource.user), borrowed(PurchaseSource.team)).wait;
    return {PurchaseSource.own: own, PurchaseSource.user: user, PurchaseSource.team: team};
  }

  /// Whether the own app user id unlocks Pro, without checking it again (see [PurchaseInfo.hasOwnPro])
  Future<bool> hasOwnPro() async => (await loadPurchaseInfo()).hasOwnPro;

  /// Saves the app user ids that the sync account ([user]) and its team ([team]) lend this client (see
  /// [PurchaseSource]). Null removes one. New app user ids are loaded from RevenueCat by the next [checkProState].
  /// Returns whether anything changed.
  Future<bool> saveBorrowedAppUserIds({required String? user, required String? team}) {
    return _updatePurchaseInfo((purchaseInfo) {
      final userChanged = _setBorrowed(purchaseInfo.user, user);
      final teamChanged = _setBorrowed(purchaseInfo.team, team);
      return userChanged || teamChanged;
    });
  }

  /// Removes the app user ids that the sync account ([user]) or its team ([team]) lent this client (e.g. after
  /// leaving them). Returns whether anything changed.
  Future<bool> removeBorrowedAppUserIds({bool user = false, bool team = false}) {
    return _updatePurchaseInfo((purchaseInfo) {
      final userChanged = user && _setBorrowed(purchaseInfo.user, null);
      final teamChanged = team && _setBorrowed(purchaseInfo.team, null);
      return userChanged || teamChanged;
    });
  }

  /// Sets the app user id of [slot] to [appUserId]. A new app user id gets an expired [PurchaseSlot.expiryDate],
  /// so that it is loaded by the next check. Returns whether it changed.
  static bool _setBorrowed(PurchaseSlot slot, String? appUserId) {
    if (slot.appUserId == appUserId) {
      return false;
    }
    slot
      ..appUserId = appUserId
      ..expiryDate = appUserId == null ? null : 0;
    return true;
  }

  /// The app user id of this client, which all purchases are made with. Created if none exists.
  Future<String> getOwnAppUserId() async {
    final appUserId = (await loadPurchaseInfo()).own.appUserId;
    if (appUserId != null) {
      return appUserId;
    }
    return _ownAppUserIdCreation ??= _createOwnAppUserId();
  }

  Future<String> _createOwnAppUserId() async {
    String? appUserId;
    await _updatePurchaseInfo((purchaseInfo) {
      // Another instance may have created one in the meantime
      appUserId = purchaseInfo.own.appUserId;
      if (appUserId != null) {
        return false;
      }
      purchaseInfo.own
        ..appUserId = appUserId = _generateOwnAppUserId()
        ..expiryDate = null;
      return true;
    });
    return appUserId!;
  }

  String _generateOwnAppUserId() {
    final random = Random.secure();
    return '$platformName-${List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
  }

  /// Whether [appUserId] can be the own app user id of this client (see [replaceOwnAppUserId]). It has to belong to
  /// this platform, otherwise purchases made with it would not unlock this platform.
  bool isValidOwnAppUserId(String appUserId) => appUserId.startsWith('$platformName-');

  /// Replaces the own app user id with [appUserId] (e.g. the one of a previous installation) if it has entitlements.
  /// Returns its active entitlements. Throws if they could not be loaded (e.g. offline).
  Future<List<Entitlement>> replaceOwnAppUserId(String appUserId) async {
    final entitlements = await revenueCatApi.loadSubscriptions(
      appUserId,
      PurchaseSource.own.countedEntitlements(appUserId),
    );
    if (entitlements.isNotEmpty) {
      await _updatePurchaseInfo((purchaseInfo) {
        purchaseInfo.own
          ..appUserId = appUserId
          ..expiryDate = _expiryDate(entitlements);
        return true;
      });
    }
    return entitlements.where((entitlement) => entitlement.isActive).toList();
  }

  Future<void> _savePending(PendingPurchase pending) async {
    await settingsDao.saveString(
      SettingsKey.purchasePending,
      jsonEncode({
        'appUserId': pending.appUserId,
        'option': pending.option.name,
        'started': pending.started.millisecondsSinceEpoch,
      }),
    );
  }

  Future<void> _deletePending() async {
    await settingsDao.saveString(SettingsKey.purchasePending, null);
  }

  Future<PendingPurchase?> _loadPending() async {
    final saved = await settingsDao.loadString(SettingsKey.purchasePending);
    if (saved == null) {
      return null;
    }
    try {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return PendingPurchase(
        json['appUserId'] as String,
        PurchaseOption.values.byName(json['option'] as String),
        DateTime.fromMillisecondsSinceEpoch(json['started'] as int),
      );
    } catch (_) {
      // Unreadable, e.g. saved by an older version
      await _deletePending();
      return null;
    }
  }

  /// Checks whether a pending purchase (see [PurchaseOutcome.pending]) was finished in the meantime.
  /// The pending purchase is discarded once it is finished or after [pendingPurchaseTimeout].
  /// If [option] is given, only a pending purchase of [option] is checked.
  Future<ResumeResult> resumePurchase([PurchaseOption? option]) async {
    final pending = await _loadPending();
    if (pending == null || (option != null && pending.option != option)) {
      return const ResumeResult(ResumeState.none);
    }
    try {
      // Purchases are always made with the own app user id
      final entitlements = await loadEntitlements(PurchaseSource.own);
      if (entitlements.any((entitlement) => entitlement.identifier == pending.option.entitlement)) {
        await _deletePending();
        return ResumeResult(ResumeState.finished, pending);
      }
    } catch (_) {
      // Offline
      return ResumeResult(ResumeState.failed, pending);
    }
    if (clock.now().difference(pending.started) > pendingPurchaseTimeout) {
      await _deletePending();
      return ResumeResult(ResumeState.expired, pending);
    }
    return ResumeResult(ResumeState.pending, pending);
  }

  /// Purchases [package] of [option] for the own app user id. Throws if the purchase failed.
  Future<PurchaseOutcome> purchase(PurchaseOption option, PurchasePackage package) async {
    final appUserId = await getOwnAppUserId();
    await _savePending(PendingPurchase(appUserId, option, clock.now()));

    final PurchaseOutcome outcome;
    try {
      outcome = await doPurchase(option, package, appUserId);
    } catch (_) {
      await _deletePending();
      rethrow;
    }

    switch (outcome) {
      case PurchaseOutcome.finished:
        await _deletePending();
        await finishPurchase();
      case PurchaseOutcome.cancelled:
        await _deletePending();
      case PurchaseOutcome.pending:
        // Checked by resumePurchase()
        break;
    }
    return outcome;
  }

  Future<void> finishPurchase() async {
    await loadEntitlements(PurchaseSource.own);
  }

  /// The packages of the offering of [option] that can be bought for [appUserId]
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId);

  /// The packages of all options (see [loadPackages])
  Future<Map<PurchaseOption, List<PurchasePackage>>> loadAllPackages(String appUserId) async {
    final packages = await [for (final option in PurchaseOption.values) loadPackages(option, appUserId)].wait;
    return {for (final option in PurchaseOption.values) option: packages[option.index]};
  }

  @protected
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId);

  /// Returns true if subscriptions were found and restored
  Future<bool> restore();
}


class UnavailablePurchaseService extends PurchaseService {
  UnavailablePurchaseService(super.settingsDao, {super.revenueCatApi});

  @override
  bool get purchasesSupported => false;

  @override
  Future<void> finishPurchase() => throw UnsupportedError('Purchases are not configured');

  @override
  Future<bool> checkProState({int? teamMemberCount}) async => false;

  @override
  Future<List<Entitlement>> loadEntitlements(PurchaseSource source, {int? teamMemberCount}) =>
      throw UnsupportedError('Purchases are not configured');

  @override
  Future<ResumeResult> resumePurchase([PurchaseOption? option]) async => const ResumeResult(ResumeState.none);

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async => [];

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) =>
      throw UnsupportedError('Purchases are not configured');

  @override
  Future<bool> restore() => throw UnsupportedError('Purchases are not configured');
}

/// Purchases are made via RevenueCat web purchase links in the browser. The package is selected on the purchase page,
/// so the whole offering is provided as a single [PurchasePackageType.webLink] package.
class WebLinkPurchaseService extends PurchaseService {
  /// Opens the web purchase link. Returns false if it could not be opened.
  final Future<bool> Function(Uri url) _openUrl;

  WebLinkPurchaseService(super.settingsDao, {super.revenueCatApi, Future<bool> Function(Uri url)? openUrl})
      : _openUrl = openUrl ?? ((url) => launchUrl(url, mode: LaunchMode.externalApplication));

  @override
  Future<List<PurchasePackage>> loadPackages(PurchaseOption option, String appUserId) async =>
      option.webLink.isEmpty ? [] : [PurchasePackage(option.offering, PurchasePackageType.webLink)];

  @override
  Future<PurchaseOutcome> doPurchase(PurchaseOption option, PurchasePackage package, String appUserId) async {
    final link = option.webLink.endsWith('/') ? option.webLink : '${option.webLink}/';
    final url = Uri.parse('$link${Uri.encodeComponent(appUserId)}');
    if (!await _openUrl(url)) {
      throw StateError('Could not open $url');
    }
    return PurchaseOutcome.pending;
  }

  @override
  Future<bool> restore() => throw UnsupportedError('Web purchases cannot be restored');
}
