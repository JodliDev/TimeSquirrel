import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

import '../l10n/gen_l10n/app_localizations.mapper.dart';
import '../methods.dart';

/// Error response of the server.
class ServerException implements Exception {
  final String message;
  final String errorKey;

  /// Additional data of the error (e.g. the entry that was refused for `errorNoEntryPermission`)
  final dynamic data;
  const ServerException(this.message, this.errorKey, [this.data]);

  @override
  String toString() {
    return message;
  }
}

class WebService {
  final http.Client client;

  /// Version of this app that is sent with every request.
  /// Not shared by all instances: a future that is created in one zone (e.g. the fake async zone of a widget test)
  /// and never completes there would block the requests of all other instances.
  /// [PackageInfo.fromPlatform] caches the loaded information, so it is only read from the platform once anyway.
  late final Future<String> _clientVersion = _loadClientVersion();

  static Future<String> _loadClientVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.buildNumber.isEmpty ? info.version : '${info.version}+${info.buildNumber}';
    }
    catch (_) {
      return 'unknown';
    }
  }

  WebService({http.Client? client}) : client = client ?? http.Client();


  dynamic parseResponseBody(String responseBody) {
    final dynamic data = jsonDecode(responseBody);
    if (data is Map && data['success'] == true) {
      return data.containsKey('data') ? data['data'] : null;
    }

    final messageKey = data is Map ? data['message'] as String? : null;
    final l10n = getAppLocalizations();
    final translatedMessage = (messageKey != null ? l10n.parseL10n(messageKey) : null) ?? messageKey ?? l10n.unknownError;
    throw ServerException(translatedMessage, messageKey ?? 'errorUnknown', data is Map ? data['data'] : null);
  }


  Future<dynamic> send(String url, Map<String, dynamic> body) async {
    final bodyJson = jsonEncode({
      ...body,
      'clientVersion': await _clientVersion,
    });
    final response = await client.post(
      Uri.parse(url),
      headers: {'Content-Type': 'application/json'},
      body: bodyJson,
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      parseResponseBody(response.body); // Should throw because success should be false
      throw 'Server responded with status ${response.statusCode}: ${response.body}';
    }
    return parseResponseBody(response.body);
  }

  /// Sends [body] like [send], but returns the response as stream as soon as the headers arrive
  /// (e.g. for a server-sent event stream). The request is cancelled once [abortTrigger] completes.
  Future<http.StreamedResponse> openStream(String url, Map<String, dynamic> body, {Future<void>? abortTrigger}) async {
    final request = http.AbortableRequest('POST', Uri.parse(url), abortTrigger: abortTrigger)
      ..headers['Content-Type'] = 'application/json'
      ..headers['Accept'] = 'text/event-stream'
      ..body = jsonEncode({
        ...body,
        'clientVersion': await _clientVersion,
      });
    return client.send(request);
  }
}