import 'package:flutter_test/flutter_test.dart';
import 'package:time_squirrel_client/services/auth_service.dart';

void main() {
  group('AuthService response parsing with localization', () {
    final authService = AuthService();

    test('successfully parses successful response', () {
      const responseBody = '{"success": true, "userId": 1, "token": "abc"}';
      final result = authService.parseResponseBody(responseBody);
      expect(result['success'], isTrue);
      expect(result['userId'], 1);
      expect(result['token'], 'abc');
    });

    test('throws translated exception for failedToCreateUser', () {
      const responseBody = '{"success": false, "message": "failedToCreateUser"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Failed to create user'),
          ),
        ),
      );
    });

    test('throws translated exception for userIdAndTokenRequired', () {
      const responseBody = '{"success": false, "message": "userIdAndTokenRequired"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('userId and token are required'),
          ),
        ),
      );
    });
  });
}
