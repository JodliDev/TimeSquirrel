import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/purchases/sdk_purchase_service.dart';

/// Where an app user id that unlocks Pro comes from (see PurchaseInfo)
enum PurchaseSource {
  /// The app user id of this client (the platform name and a random string). All purchases are made with it
  own,

  /// Borrowed from the sync account (see `User.purchaseId` of the server). Only its pro_sync and cloud_sync count
  user,

  /// Borrowed from the team (see `Team.purchaseId` of the server). Only its team subscription counts
  team;

  /// The entitlements of [appUserId] that unlock Pro for this source. A device purchase only counts on the platform
  /// it was bought on.
  List<String> countedEntitlements(String appUserId) => switch (this) {
        own => [
            if (appUserId.startsWith('$platformName-')) revenueCatEntitlementProDevice,
            revenueCatEntitlementProSync,
            revenueCatEntitlementCloudSync,
            revenueCatEntitlementProTeam5,
            revenueCatEntitlementProTeamUnlimited,
          ],
        user => [revenueCatEntitlementProSync, revenueCatEntitlementCloudSync],
        team => [revenueCatEntitlementProTeam5, revenueCatEntitlementProTeamUnlimited],
      };
}

/// Most members of a team whose Pro comes from pro_team_5 (see [PurchaseOption.team5]). With more members, the team
/// subscription does not unlock anything (the server locks the cloud sync of such teams as well).
const team5MemberLimit = 5;

/// The most members that [entitlement] unlocks Pro for, null if it is not limited
int? memberLimitOf(String entitlement) => entitlement == revenueCatEntitlementProTeam5 ? team5MemberLimit : null;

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
/// `setPurchaseId` (see SHOP_API_KEYS of the server)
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

/// The plans of the shop, ordered by what they unlock: each plan includes everything of the plans before it.
/// All of them are bought with the own app user id (see [PurchaseSource.own]).
enum PurchaseOption {
  /// Pro on this platform
  device(revenueCatOfferingProDevice, revenueCatEntitlementProDevice, revenueCatWebLinkProDevice),

  /// Pro on all devices of the sync account
  sync(revenueCatOfferingProSync, revenueCatEntitlementProSync, revenueCatWebLinkProSync),

  /// The cloud sync and Pro on all devices of the sync account
  cloud(revenueCatOfferingCloudSync, revenueCatEntitlementCloudSync, revenueCatWebLinkCloudSync),

  /// Pro for up to [team5MemberLimit] members of the team, including the cloud sync if the team uses the cloud server
  team5(revenueCatOfferingProTeam5, revenueCatEntitlementProTeam5, revenueCatWebLinkProTeam5),

  /// Pro for all members of the team, including the cloud sync if the team uses the cloud server.
  /// Named `team` (not teamUnlimited), since the names are stored in pending purchases (see [PendingPurchase])
  teamUnlimited(revenueCatOfferingProTeamUnlimited, revenueCatEntitlementProTeamUnlimited, revenueCatWebLinkProTeamUnlimited);

  final String offering;
  final String entitlement;
  final String webLink;

  const PurchaseOption(this.offering, this.entitlement, this.webLink);

  /// The plans that include this one. A team purchase only includes [cloud] for teams of the cloud server.
  /// [teamUnlimited] includes [team5], since it unlocks the same for any number of members.
  List<PurchaseOption> includedIn() => values.sublist(index + 1);

  bool get isTeam => this == team5 || this == teamUnlimited;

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