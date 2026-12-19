import 'package:http/http.dart' as http;

import '../database/database.dart';
import 'web_service.dart';

/// Removes surrounding whitespace and trailing slashes of [url]
String cleanServerUrl(String url) => url.trim().replaceAll(RegExp(r'/+$'), '');

/// Turns a domain name (e.g. `example.com`) into a server url. Defaults to https if no scheme is provided.
String serverUrlFromDomain(String domain) {
  final url = cleanServerUrl(domain);
  return url.contains('://') ? url : 'https://$url';
}

/// Sends requests to the API of a TimeSquirrel server (see [WebService] for the format of responses and errors)
class ServerClient {
  final WebService web;

  ServerClient({WebService? web}) : web = web ?? WebService();

  /// Sends [body] to [path] (e.g. `/api/join/request`) of the server [baseUrl], without a session
  Future<dynamic> send(String baseUrl, String path, [Map<String, dynamic> body = const {}]) {
    return web.send('${cleanServerUrl(baseUrl)}$path', body);
  }

  /// Sends [body] to [path] of the server of [state], with the session of [state]
  Future<dynamic> sendAuthenticated(SyncState state, String path, [Map<String, dynamic> body = const {}]) {
    return send(state.url, path, {
      'userId': state.userId,
      'token': state.token,
      ...body,
    });
  }

  /// Opens the stream [path] (e.g. server-sent events) of the server of [state] with the session of [state]
  /// (see [WebService.openStream])
  Future<http.StreamedResponse> openAuthenticatedStream(SyncState state, String path, {Future<void>? abortTrigger}) {
    return web.openStream(
      '${cleanServerUrl(state.url)}$path',
      {'userId': state.userId, 'token': state.token},
      abortTrigger: abortTrigger,
    );
  }
}
