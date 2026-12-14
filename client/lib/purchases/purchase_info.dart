import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';

/// An app user id and how long its subscription unlocks Pro
class PurchaseSlot {
  String? appUserId;

  /// Latest expiry in milliseconds of the entitlements of [appUserId] that count for its source (see
  /// [PurchaseSource.countedEntitlements]), including expired ones. Lifetime purchases count until
  /// [lifetimeDuration] after they were loaded. Null if no entitlement was found (or it was never loaded).
  int? expiryDate;

  PurchaseSlot({this.appUserId, this.expiryDate});

  factory PurchaseSlot.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return PurchaseSlot();
    }
    return PurchaseSlot(appUserId: json['appUserId'] as String?, expiryDate: json['expiryDate'] as int?);
  }

  Map<String, dynamic> toJson() => {'appUserId': appUserId, 'expiryDate': expiryDate};

  /// Whether [expiryDate] did not pass yet
  bool get isActive => expiryDate != null && expiryDate! > clock.now().millisecondsSinceEpoch;
}

/// How long a lifetime purchase counts after it was loaded (see [PurchaseSlot.expiryDate])
const lifetimeDuration = Duration(days: 5 * 365);

/// The app user ids whose subscriptions unlock Pro on this device (see [PurchaseSource]).
/// Stored as signed string, so that it cannot be changed outside the app.
class PurchaseInfo {
  final PurchaseSlot own;
  final PurchaseSlot user;
  final PurchaseSlot team;

  PurchaseInfo({PurchaseSlot? own, PurchaseSlot? user, PurchaseSlot? team})
      : own = own ?? PurchaseSlot(),
        user = user ?? PurchaseSlot(),
        team = team ?? PurchaseSlot();

  factory PurchaseInfo.fromJson(String json) {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (_) {
      return PurchaseInfo();
    }
    if (decoded is! Map<String, dynamic>) {
      return PurchaseInfo();
    }
    if (!decoded.containsKey('own')) {
      return _fromOldFormat(decoded);
    }
    return PurchaseInfo(
      own: PurchaseSlot.fromJson(decoded['own']),
      user: PurchaseSlot.fromJson(decoded['user']),
      team: PurchaseSlot.fromJson(decoded['team']),
    );
  }

  /// Keeps the device app user id of older versions. If it had purchases, it is loaded again with the next check.
  static PurchaseInfo _fromOldFormat(Map<String, dynamic> map) {
    final deviceId = map['appUserIds']?['device'];
    if (deviceId is! String) {
      return PurchaseInfo();
    }
    final hadPurchase = map['proExpiry']?['device'] != null || map['lifetimePro']?['device'] == true;
    return PurchaseInfo(own: PurchaseSlot(appUserId: deviceId, expiryDate: hadPurchase ? 0 : null));
  }

  String toJsonString() => jsonEncode({
        'own': own.toJson(),
        'user': user.toJson(),
        'team': team.toJson(),
      });

  PurchaseSlot slot(PurchaseSource source) => switch (source) {
        PurchaseSource.own => own,
        PurchaseSource.user => user,
        PurchaseSource.team => team,
      };

  /// Whether the own app user id unlocks Pro (without checking it again)
  bool get hasOwnPro => own.isActive;
}
