import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/services/web_service.dart';

import 'helpers/fake_server.dart';

void main() {
  test('sends the version of the app with every request, together with the body', () async {
    final server = FakeServer();
    final web = server.createWebService();

    await web.send('http://testserver.com/api/first', {'userId': 42, 'token': 'token'});
    await web.send('http://testserver.com/api/second', {});

    // The version is set in flutter_test_config.dart
    expect(server.requests.map((request) => request.clientVersion), ['1.0.0+1', '1.0.0+1']);
    expect(server.requests.first.body, {'userId': 42, 'token': 'token'});
    expect(server.requests.last.body, isEmpty);
  });

  test('sends JSON', () async {
    final server = FakeServer();

    await server.createWebService().send('http://testserver.com/api/sync', {});

    expect(server.requests.single.method, 'POST');
    expect(server.requests.single.headers['content-type'], contains('application/json'));
  });

  test('returns the data of successful answers and throws the message of failed ones', () async {
    final server = FakeServer((request) => request.path == '/api/ok' ? {'value': 1} : const FakeServerError('errorUnknown'));
    final web = server.createWebService();

    expect(await web.send('http://testserver.com/api/ok', {}), {'value': 1});
    await expectLater(
      web.send('http://testserver.com/api/fail', {}),
      throwsA(isA<ServerException>().having((e) => e.errorKey, 'errorKey', 'errorUnknown')),
    );
  });
}
