import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import '../l10n/gen_l10n/app_localizations.dart';
import '../l10n/gen_l10n/app_localizations.mapper.dart';

AppLocalizations getAppLocalizations([Locale? locale]) {
  final targetLocale = locale ?? ui.PlatformDispatcher.instance.locale;
  try {
    return lookupAppLocalizations(targetLocale);
  } catch (_) {
    return lookupAppLocalizations(const Locale('en'));
  }
}

class AuthService {
  final String baseUrl;

  AuthService({this.baseUrl = 'http://localhost:3000'});

  Map<String, dynamic> parseResponseBody(String responseBody) {
    final dynamic data = jsonDecode(responseBody);
    if (data is Map<String, dynamic> && data['success'] == true) {
      return data;
    }

    final messageKey = data is Map<String, dynamic> ? data['message'] as String? : null;
    final l10n = getAppLocalizations();
    final translatedMessage = (messageKey != null ? l10n.parseL10n(messageKey) : null) ?? messageKey ?? l10n.unknownError;
    throw Exception(translatedMessage);
  }

  Future<bool> confirmSession(int userId, String token) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/confirmSession'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'userId': userId,
          'token': token,
        }),
      );

      final data = parseResponseBody(response.body);
      return data['success'] == true;
    } catch (_) {
      return false;
    }
  }
}
