import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';

class AuthState {
  final int? userId;
  final String? token;
  final bool isLoading;
  final String? error;

  AuthState({this.userId, this.token, this.isLoading = false, this.error});

  bool get isAuthenticated => userId != null && token != null;

  AuthState copyWith({int? userId, String? token, bool? isLoading, String? error}) {
    return AuthState(
      userId: userId ?? this.userId,
      token: token ?? this.token,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  static const String _userIdKey = 'userId';
  static const String _tokenKey = 'token';

  @override
  AuthState build() {
    // Schedule the session load for after the build phase
    Future.microtask(() => _loadSession());
    return AuthState();
  }

  AuthService get _authService => ref.read(_authServiceProvider);

  Future<void> _loadSession() async {
    state = state.copyWith(isLoading: true);
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt(_userIdKey);
    final token = prefs.getString(_tokenKey);

    if (userId != null && token != null) {
      try {
        final isValid = await _authService.confirmSession(userId, token);
        if (isValid) {
          state = AuthState(userId: userId, token: token);
        } else {
          await _clearSession();
          state = AuthState();
        }
      } catch (e) {
        await _clearSession();
        state = AuthState();
      }
    } else {
      state = AuthState();
    }
  }

  Future<void> login(String username, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      final result = await _authService.login(username, password);
      final userId = result['userId'] as int;
      final token = result['token'] as String;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_userIdKey, userId);
      await prefs.setString(_tokenKey, token);

      state = AuthState(userId: userId, token: token);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> register(String username, String password) async {
    state = state.copyWith(isLoading: true, error: null);
    try {
      await _authService.register(username, password);
      await login(username, password);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> logout() async {
    await _clearSession();
    state = AuthState();
  }

  Future<void> _clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_userIdKey);
    await prefs.remove(_tokenKey);
  }
}

final _authServiceProvider = Provider((ref) => AuthService());
final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
