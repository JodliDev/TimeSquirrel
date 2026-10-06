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

    test('throws translated exception for usernameAndPasswordRequired', () {
      const responseBody = '{"success": false, "message": "usernameAndPasswordRequired"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Username and password are required'),
          ),
        ),
      );
    });

    test('throws translated exception for invalidUsernameOrPassword', () {
      const responseBody = '{"success": false, "message": "invalidUsernameOrPassword"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Invalid username or password'),
          ),
        ),
      );
    });

    test('throws translated exception for usernameTooShort', () {
      const responseBody = '{"success": false, "message": "usernameTooShort"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Username should have at least 5 characters'),
          ),
        ),
      );
    });

    test('throws translated exception for usernameNoSpecialCharacters', () {
      const responseBody = '{"success": false, "message": "usernameNoSpecialCharacters"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Username should use no special characters'),
          ),
        ),
      );
    });

    test('throws translated exception for passwordTooShort', () {
      const responseBody = '{"success": false, "message": "passwordTooShort"}';
      expect(
        () => authService.parseResponseBody(responseBody),
        throwsA(
          isA<Exception>().having(
            (e) => e.toString(),
            'message',
            contains('Password should have at least 8 characters'),
          ),
        ),
      );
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
