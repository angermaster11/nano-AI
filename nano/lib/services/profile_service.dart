import 'package:dio/dio.dart';
import 'token_storage.dart';
import 'auth_service.dart';

class UserProfileData {
  final String id;
  final String email;
  final String fullName;
  final String? avatarUrl;
  final String? phone;
  final String? bio;

  const UserProfileData({
    required this.id,
    required this.email,
    required this.fullName,
    this.avatarUrl,
    this.phone,
    this.bio,
  });

  factory UserProfileData.fromJson(Map<String, dynamic> j) => UserProfileData(
        id: j['id']?.toString() ?? '',
        email: j['email']?.toString() ?? '',
        fullName: j['full_name']?.toString() ?? '',
        avatarUrl: j['avatar_url']?.toString(),
        phone: j['phone']?.toString(),
        bio: j['bio']?.toString(),
      );

  UserProfileData copyWith({
    String? fullName,
    String? bio,
    String? phone,
    String? avatarUrl,
  }) =>
      UserProfileData(
        id: id,
        email: email,
        fullName: fullName ?? this.fullName,
        avatarUrl: avatarUrl ?? this.avatarUrl,
        phone: phone ?? this.phone,
        bio: bio ?? this.bio,
      );
}

class ProfileService {
  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AuthService.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  static Future<Options> _authOptions() async {
    final token = await TokenStorage.getAccessToken();
    return Options(headers: {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    });
  }

  /// Fetch current user profile from backend
  static Future<UserProfileData?> getProfile() async {
    try {
      final res = await _dio.get('/profile/me', options: await _authOptions());
      if (res.statusCode == 200) {
        return UserProfileData.fromJson(res.data as Map<String, dynamic>);
      }
    } catch (_) {}
    return null;
  }

  /// Update profile fields — returns error string or null on success
  static Future<String?> updateProfile({
    String? fullName,
    String? bio,
    String? phone,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (fullName != null) body['full_name'] = fullName;
      if (bio != null) body['bio'] = bio;
      if (phone != null) body['phone'] = phone;

      if (body.isEmpty) return null;

      final res = await _dio.patch(
        '/profile/me',
        data: body,
        options: await _authOptions(),
      );
      if (res.statusCode == 200) return null;
      return res.data['detail']?.toString() ?? 'Update failed';
    } on DioException catch (e) {
      if (e.response != null) {
        return e.response!.data['detail']?.toString() ?? 'Update failed';
      }
      return 'Cannot reach server';
    }
  }
}
