import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:time_squirrel_client/database/database.dart';
import 'package:time_squirrel_client/services/account_service.dart';
import 'package:time_squirrel_client/services/purchase_id_service.dart';
import 'package:time_squirrel_client/services/purchase_service.dart';
import 'package:time_squirrel_client/services/server_client.dart';
import 'package:time_squirrel_client/services/sync_service.dart';
import 'package:time_squirrel_client/services/web_service.dart';

/// A request that was sent to a [FakeServer]
class FakeRequest {
  final String method;
  final Uri url;
  final Map<String, String> headers;

  /// The body without [clientVersion], which is sent with every request
  final Map<String, dynamic> body;

  /// The version of the app that was sent with the request (see [WebService.send])
  final Object? clientVersion;

  const FakeRequest(this.method, this.url, this.headers, this.body, this.clientVersion);

  String get path => url.path;

  @override
  String toString() => '$url $body';
}

/// Lets a [FakeServer] answer with an error, as the server does (see [WebService.parseResponseBody])
class FakeServerError {
  /// Key of the error message, e.g. `errorPaymentExpired`
  final String message;
  final Object? data;
  final int statusCode;

  const FakeServerError(this.message, {this.data, this.statusCode = 200});
}

/// Answers a request to a [FakeServer]. Returns the `data` of a successful answer, a [FakeServerError] to fail,
/// or an [http.Response] to answer with something else (e.g. an invalid answer).
/// Throwing (e.g. an [http.ClientException]) simulates that the server can not be reached.
typedef FakeServerHandler = FutureOr<Object?> Function(FakeRequest request);

/// A fake TimeSquirrel server for [WebService]. Records all requests in [requests] and answers them with [handler].
/// Without a [handler], every request succeeds without data.
class FakeServer {
  FakeServerHandler? handler;

  final List<FakeRequest> requests = [];

  FakeServer([this.handler]);

  late final http.Client client = MockClient((request) async {
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    final clientVersion = body.remove('clientVersion');
    final fakeRequest = FakeRequest(request.method, request.url, request.headers, body, clientVersion);
    requests.add(fakeRequest);

    final answer = await handler?.call(fakeRequest);
    return switch (answer) {
      http.Response() => answer,
      FakeServerError(:final message, :final data, :final statusCode) =>
        http.Response(jsonEncode({'success': false, 'message': message, 'data': data}), statusCode),
      _ => http.Response(jsonEncode({'success': true, 'data': answer}), 200),
    };
  });

  /// A new [WebService] that sends its requests to this server
  WebService createWebService() => WebService(client: client);

  /// A new [ServerClient] that sends its requests to this server
  ServerClient createServerClient() => ServerClient(web: createWebService());

  /// The paths of all requests, in the order they were sent
  List<String> get paths => [for (final request in requests) request.path];

  /// The bodies of all requests to [path], in the order they were sent
  List<Map<String, dynamic>> bodiesOf(String path) => [
        for (final request in requests)
          if (request.path == path) request.body,
      ];

  /// The body of the last request to [path], or null if there was none
  Map<String, dynamic>? lastBodyOf(String path) {
    final bodies = bodiesOf(path);
    return bodies.isEmpty ? null : bodies.last;
  }
}

/// Name of this device in tests. The default reads it from the platform, which does not answer in tests
Future<String> testDeviceName() async => 'Test device';

/// A [SyncService] for [db] that does not start on its own and sends its requests to [server]
SyncService createTestSyncService(AppDatabase db, [FakeServer? server]) => SyncService(
      db: db,
      server: (server ?? FakeServer()).createServerClient(),
      autoInit: false,
    );

/// An [AccountService] for [db] that sends its requests to [server]
AccountService createTestAccountService(AppDatabase db, [FakeServer? server]) {
  final client = (server ?? FakeServer()).createServerClient();
  return AccountService(
    db: db,
    server: client,
    purchaseIds: PurchaseIdService(db: db, server: client, purchaseService: createPurchaseService(db.settingsDao)),
    getDeviceName: testDeviceName,
  );
}
