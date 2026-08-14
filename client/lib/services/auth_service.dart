import 'dart:convert';
import 'package:http/http.dart' as http;

class AuthService {
  final String baseUrl;

  AuthService({this.baseUrl = 'http://localhost:3000'});

  Future<Map<String, dynamic>> login(String username, String password, {String description = 'Flutter App'}) async {
    final response = await http.post(
      Uri.parse('$baseUrl/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': password,
        'description': description,
      }),
    );

    final data = jsonDecode(response.body);
    if ((response.statusCode == 201 || response.statusCode == 200) && data['success'] == true) {
      return data;
    } else {
      throw Exception(data['message'] ?? 'Failed to login');
    }
  }

  Future<Map<String, dynamic>> register(String username, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/register'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'username': username,
        'password': password,
      }),
    );

    final data = jsonDecode(response.body);
    if ((response.statusCode == 201 || response.statusCode == 200) && data['success'] == true) {
      return data;
    } else {
      throw Exception(data['message'] ?? 'Failed to register');
    }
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

      if (response.statusCode == 201 || response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
    } catch (_) {}
    return false;
  }
}
