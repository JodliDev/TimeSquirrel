import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:time_squirrel_client/purchases/purchase_values.dart';

class RevenueCatApi {
  static const _apiUrl = 'https://api.revenuecat.com/v1/subscribers/';

  final String apiKey;
  final http.Client client;

  RevenueCatApi(this.apiKey, {http.Client? client}) : client = client ?? http.Client();

  /// Loads the entitlements of [appUserId] that are part of [allowedEntitlements], including expired ones.
  /// Throws if the request fails (e.g. offline).
  Future<List<Entitlement>> loadSubscriptions(String appUserId, List<String> allowedEntitlements) async {
    final response = await client.get(
      Uri.parse('$_apiUrl${Uri.encodeComponent(appUserId)}'),
      headers: {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      },
    );
    // RevenueCat creates unknown subscribers on the first request and answers with 201 instead of 200
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException('RevenueCat request failed with status ${response.statusCode}', response.request?.url);
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final entitlements = (json['subscriber']?['entitlements'] as Map<String, dynamic>?) ?? {};
    return [
      for (final entry in entitlements.entries)
        if (allowedEntitlements.contains(entry.key))
          Entitlement(entry.key, _expiry(entry.value as Map<String, dynamic>)),
    ];
  }

  /// The end of the entitlement including the grace period. Null for lifetime entitlements.
  DateTime? _expiry(Map<String, dynamic> entitlement) {
    final expires = DateTime.tryParse(entitlement['expires_date'] as String? ?? '');
    if (expires == null) {
      return null;
    }
    final grace = DateTime.tryParse(entitlement['grace_period_expires_date'] as String? ?? '');
    return grace != null && grace.isAfter(expires) ? grace : expires;
  }
}
