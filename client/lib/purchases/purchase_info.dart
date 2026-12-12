import 'package:clock/clock.dart';
import 'dart:convert';

import 'package:time_squirrel_client/constants.dart';
import 'package:time_squirrel_client/purchases/purchase_values.dart';


class PurchaseInfo {
  late final Map<AppUserIdType, String?> appUserIds;
  late final Map<AppUserIdType, int?> proExpiry;
  late final Map<AppUserIdType, bool?> lifetimePro;

  /// All entitlements (active or expired) that were found for the app user id of each type, with their expiry in
  /// milliseconds (null for lifetime entitlements)
  /// Cached for the shop. [proExpiry] is used for pro state check
  late final Map<AppUserIdType, Map<String, int?>> entitlements;
  final AccountAppUserIds accountAppUserIds;

  PurchaseInfo.fromJson(String json, this.accountAppUserIds) {
    final decoded = jsonDecode(json);
    final Map<String, dynamic> map = decoded is Map<String, dynamic> ? decoded : {};

    appUserIds = {for (final type in AppUserIdType.values) type: map['appUserIds']?[type.name] as String?};
    proExpiry = {for (final type in AppUserIdType.values) type: map['proExpiry']?[type.name] as int?};
    lifetimePro = {for (final type in AppUserIdType.values) type: map['lifetimePro']?[type.name] as bool?};
    entitlements = {
      for (final type in AppUserIdType.values) type: _parseEntitlements(map['entitlements']?[type.name]),
    };
  }

  static Map<String, int?> _parseEntitlements(Object? json) => {
        if (json is Map<String, dynamic>)
          for (final entry in json.entries)
            if (entry.value == null || entry.value is int) entry.key: entry.value as int?,
      };

  String toJsonString() {
    return jsonEncode({
      'appUserIds': {
        for (final entry in appUserIds.entries) entry.key.name: entry.value,
      },
      'proExpiry': {
        for (final entry in proExpiry.entries) entry.key.name: entry.value,
      },
      'lifetimePro': {
        for (final entry in lifetimePro.entries) entry.key.name: entry.value,
      },
      'entitlements': {
        for (final entry in entitlements.entries) entry.key.name: entry.value,
      },
    });
  }

  bool isValid() {
    for (final entry in appUserIds.entries) {
      final appUserId = entry.value;
      final mapType = entry.key;
      final isValid = appUserId == null
        ? (proExpiry[mapType] == null && lifetimePro[mapType] == null)
        : isValidUserAppId(mapType, appUserId, accountAppUserIds);

      if (!isValid) {
        return false;
      }
    }
    return true;
  }

  /// The cached entitlements that are still active. Entitlements of an app user id that is not valid anymore (e.g.
  /// of a sync account this device is no longer connected to) are ignored.
  List<Entitlement> activeEntitlements() => [
        for (final type in AppUserIdType.values)
          if (isValidUserAppId(type, appUserIds[type], accountAppUserIds))
            for (final entry in entitlements[type]!.entries)
              Entitlement(entry.key, entry.value == null ? null : DateTime.fromMillisecondsSinceEpoch(entry.value!)),
      ].where((entitlement) => entitlement.isActive).toList();

  bool hasLifetime() {
    for (final value in lifetimePro.values) {
      if (value ?? false) {
        return true;
      }
    }
    return false;
  }

  bool hasSubscription() {
    final now = clock.now();
    for (final expiry in proExpiry.values) {
      if (expiry != null && DateTime.fromMillisecondsSinceEpoch(expiry).isAfter(now)) {
        return true;
      }
    }
    return false;
  }

  static AppUserIdType? getAppUserIdType(String appUserId) {
    if (appUserId.isEmpty) {
      return null;
    }
    final split = appUserId.split('-');
    if (split.length != 2) {
      return null;
    }
    return switch (split[0]) {
      appUserIdTypeSync => AppUserIdType.sync,
      appUserIdTypeTeam => AppUserIdType.team,
      _ => AppUserIdType.device,
    };
  }

  /// Whether [appUserId] is an app user id of [type] that can be used on this device: device app user ids have to
  /// belong to this platform, the others have to be the current ones of the sync account (see [accountAppUserIds])
  static bool isValidUserAppId(AppUserIdType type, String? appUserId, AccountAppUserIds accountAppUserIds) {
    final appUserIdType = appUserId == null ? null : getAppUserIdType(appUserId);
    if (appUserIdType != type) {
      return false;
    }
    return switch (appUserIdType) {
      AppUserIdType.device => appUserId?.startsWith(platformName) ?? false,
      AppUserIdType.sync || AppUserIdType.team => appUserId == accountAppUserIds.of(type),
      null => false,
    };
  }
}