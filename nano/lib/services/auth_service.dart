import 'package:dio/dio.dart';
import 'token_storage.dart';

/// All HTTP calls to the FastAPI backend.
class AuthService {
  // Change to your machine's LAN IP so device/emulator can reach the backend.
  static const String baseUrl = 'http://10.235.193.24:8000';

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Content-Type': 'application/json'},
    ),
  );

  // ── SIGN UP ────────────────────────────────────────────────────────────────

  /// Returns null on success, or an error message string.
  static Future<String?> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post('/auth/signup', data: {
        'full_name': fullName,
        'email': email,
        'password': password,
      });
      if (res.statusCode == 201 || res.statusCode == 200) {
        final tokens = res.data['tokens'] as Map<String, dynamic>?;
        if (tokens != null) {
          await TokenStorage.saveTokens(
            accessToken: tokens['access_token'] ?? '',
            refreshToken: tokens['refresh_token'] ?? '',
            email: email,
          );
        }
        return null; // success
      }
      return res.data['detail']?.toString() ?? 'Sign up failed';
    } on DioException catch (e) {
      return _parseError(e);
    }
  }

  // ── SIGN IN ────────────────────────────────────────────────────────────────

  static Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final res = await _dio.post('/auth/login', data: {
        'email': email,
        'password': password,
      });
      if (res.statusCode == 200) {
        final tokens = res.data['tokens'] as Map<String, dynamic>?;
        if (tokens != null) {
          await TokenStorage.saveTokens(
            accessToken: tokens['access_token'] ?? '',
            refreshToken: tokens['refresh_token'] ?? '',
            email: email,
          );
        }
        return null; // success
      }
      return res.data['detail']?.toString() ?? 'Sign in failed';
    } on DioException catch (e) {
      return _parseError(e);
    }
  }

  // ── SIGN OUT ───────────────────────────────────────────────────────────────

  static Future<void> signOut() async {
    final token = await TokenStorage.getAccessToken();
    final refresh = await TokenStorage.getRefreshToken();
    try {
      await _dio.post(
        '/auth/logout',
        data: {'refresh_token': refresh ?? ''},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
    } catch (_) {
      // Even if request fails, clear local tokens
    }
    await TokenStorage.clear();
  }

  // ── GOOGLE SIGN IN ─────────────────────────────────────────────────────────

  /// Returns the Supabase Google OAuth redirect URL.
  static Future<String?> getGoogleSignInUrl() async {
    try {
      final res = await _dio.get('/auth/google');
      return res.data['url'] as String?;
    } on DioException {
      return null;
    }
  }

  // ── Google OAuth callback (after redirect) ─────────────────────────────────

  static Future<String?> handleGoogleCallback(String code) async {
    try {
      final res = await _dio.get('/auth/google/callback', queryParameters: {'code': code});
      if (res.statusCode == 200) {
        final tokens = res.data['tokens'] as Map<String, dynamic>?;
        if (tokens != null) {
          await TokenStorage.saveTokens(
            accessToken: tokens['access_token'] ?? '',
            refreshToken: tokens['refresh_token'] ?? '',
          );
        }
        return null;
      }
      return res.data['detail']?.toString() ?? 'Google sign-in failed';
    } on DioException catch (e) {
      return _parseError(e);
    }
  }

  // ── helpers ────────────────────────────────────────────────────────────────

  static String _parseError(DioException e) {
    if (e.response != null) {
      final data = e.response!.data;
      if (data is Map) return data['detail']?.toString() ?? e.message ?? 'Error';
      return data?.toString() ?? e.message ?? 'Error';
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'Connection timed out. Is the backend running?';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'Cannot reach server. Check your network or backend URL.';
    }
    return e.message ?? 'Unknown error';
  }
}
