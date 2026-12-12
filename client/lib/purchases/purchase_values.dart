import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/purchases/sdk_purchase_service.dart';

enum AppUserIdType {
  /// Created randomly for each platform (see [platformName])
  device,

  /// Derived from the sync account (see SyncState.generateSyncAppUserId)
  sync,

  /// Derived from the team of the sync account (see TeamState.generateTeamAppUserId)
  team;

  /// Whether the app user id is derived from the sync account or its team instead of being stored on the device
  bool get isAccountBound => this != device;
}

String get platformName {
  if (kIsWeb) return 'Web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
}

/// Purchases are made via web purchase links even where purchases_flutter is supported. Set with
/// `--dart-define=PURCHASES=web` for builds that are not installed from a store (e.g. the .dmg for macOS), where the
/// store SDK cannot sell anything. Implied if the SDK is left out of the build (see sdk_purchase_service_stub.dart).
const useWebPurchases = String.fromEnvironment('PURCHASES') == 'web' || !storeSdkIncluded;


/// Whether purchases are made via purchases_flutter on the current platform
final usePurchaseSdk =
    !useWebPurchases &&
        (kIsWeb ||
            defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS);

/// The store whose API key is used on the current platform, named as the server expects it in
/// `payment/confirmCloudPayment` (see SHOP_API_KEYS of the server)
final revenueCatShop = revenueCatApiTest.isNotEmpty
    ? 'test'
    : (kIsWeb || useWebPurchases
      ? 'web'
      : switch (defaultTargetPlatform) {
        TargetPlatform.android => 'android',
        TargetPlatform.iOS => 'ios',
        TargetPlatform.macOS => 'macos',
        _ => 'web', // Only used for the v1 API, purchases are made via the web purchase links
    });


/// The API key of [revenueCatShop]. Empty if purchases are not configured.
final revenueCatApiKey = switch (revenueCatShop) {
  'test' => revenueCatApiTest,
  'android' => revenueCatApiAndroid,
  'ios' => revenueCatApiIos,
  'macos' => revenueCatApiMacOS,
  _ => revenueCatApiWeb,
};

/// The plans of the shop, ordered by what they unlock: each plan includes everything of the plans before it
enum PurchaseOption {
  /// Pro on this platform
  device(revenueCatOfferingProDevice, revenueCatEntitlementProDevice, revenueCatWebLinkProDevice, AppUserIdType.device),

  /// Pro on all devices of the sync account
  sync(revenueCatOfferingProSync, revenueCatEntitlementProSync, revenueCatWebLinkProSync, AppUserIdType.sync),

  /// The cloud sync and Pro on all devices of the sync account
  cloud(revenueCatOfferingCloudSync, revenueCatEntitlementCloudSync, revenueCatWebLinkCloudSync, AppUserIdType.sync),

  /// Pro for all members of the team, including the cloud sync if the team uses the cloud server
  team(revenueCatOfferingProTeam, revenueCatEntitlementProTeam, revenueCatWebLinkTeam, AppUserIdType.team);

  final String offering;
  final String entitlement;
  final String webLink;
  final AppUserIdType appUserIdType;

  const PurchaseOption(this.offering, this.entitlement, this.webLink, this.appUserIdType);

  /// The plans that include this one. A team purchase only includes [cloud] for teams of the cloud server, but its
  /// app user id is bound to the server (see TeamState.generateTeamAppUserId), so it is never active for an account
  /// of a different server.
  List<PurchaseOption> includedIn() => values.sublist(index + 1);

  static PurchaseOption? byEntitlement(String entitlement) =>
      values.where((option) => option.entitlement == entitlement).firstOrNull;
}

/// An entitlement of a RevenueCat customer
class Entitlement {
  final String identifier;

  /// Null for lifetime purchases
  final DateTime? expiry;

  const Entitlement(this.identifier, this.expiry);

  bool get isLifetime => expiry == null;

  bool get isActive => expiry == null || expiry!.isAfter(clock.now());
}

enum PurchasePackageType {
  lifetime,
  annual,
  sixMonth,
  threeMonth,
  twoMonth,
  monthly,
  weekly,
  custom,

  /// The whole offering, purchased via a web purchase link where the package is selected
  webLink,
}

/// A package of an offering that can be purchased. Independent of purchases_flutter, because it is not part of every
/// build.
class PurchasePackage {
  final String identifier;
  final PurchasePackageType type;

  /// Title of the product in the store. Null if not available.
  final String? title;

  /// Localized price. Null if prices are not available (see [PurchaseService.showsPrices]).
  final String? price;

  const PurchasePackage(this.identifier, this.type, {this.title, this.price});
}

enum PurchaseOutcome {
  /// The purchase was completed and the subscriptions were reloaded
  finished,

  /// The purchase was started but not completed yet (e.g. in the browser for web purchase links)
  pending,

  /// The purchase was cancelled by the user
  cancelled,
}

/// A purchase that was started but whose result is not known yet
class PendingPurchase {
  final String appUserId;
  final PurchaseOption option;
  final DateTime started;

  const PendingPurchase(this.appUserId, this.option, this.started);
}

enum ResumeState {
  /// There was no pending purchase
  none,

  /// The pending purchase was finished
  finished,

  /// The pending purchase is still unfinished
  pending,

  /// The pending purchase was not finished in time (see [pendingPurchaseTimeout]) and was discarded
  expired,

  /// The state could not be loaded (e.g. offline)
  failed,
}

class ResumeResult {
  final ResumeState state;
  final PendingPurchase? purchase;

  const ResumeResult(this.state, [this.purchase]);
}

/// How long a pending purchase is checked for being finished
const pendingPurchaseTimeout = Duration(hours: 24);

final allowedEntitlements = {
  AppUserIdType.device: [revenueCatEntitlementProDevice, revenueCatEntitlementProSync, revenueCatEntitlementCloudSync],
  AppUserIdType.sync: useWebPurchases
      ? [revenueCatEntitlementProSync, revenueCatEntitlementCloudSync]
      : [revenueCatEntitlementProDevice, revenueCatEntitlementProSync, revenueCatEntitlementCloudSync],
  AppUserIdType.team: [revenueCatEntitlementProTeam],
};

/// The app user ids that are derived from the sync account (see [AppUserIdType.isAccountBound]).
/// Null if sync is not set up or the account is not part of a team.
typedef AccountAppUserIds = ({String? sync, String? team});

extension AccountAppUserIdsExtension on AccountAppUserIds {
  String? of(AppUserIdType type) => switch (type) {
        AppUserIdType.device => null,
        AppUserIdType.sync => sync,
        AppUserIdType.team => team,
      };
}

const AccountAppUserIds noAccountAppUserIds = (sync: null, team: null);