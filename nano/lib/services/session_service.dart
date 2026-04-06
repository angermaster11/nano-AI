import 'package:dio/dio.dart';
import 'auth_service.dart';
import 'token_storage.dart';

class ChatSession {
  final String id;
  final String userId;
  final String title;
  final String preview;
  final DateTime createdAt;
  final DateTime updatedAt;

  const ChatSession({
    required this.id,
    required this.userId,
    required this.title,
    required this.preview,
    required this.createdAt,
    required this.updatedAt,
  });

  factory ChatSession.fromJson(Map<String, dynamic> j) => ChatSession(
        id: j['id']?.toString() ?? '',
        userId: j['user_id']?.toString() ?? '',
        title: j['title']?.toString() ?? 'New Chat',
        preview: j['preview']?.toString() ?? '',
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(j['updated_at']?.toString() ?? '') ??
            DateTime.now(),
      );

  /// Human-readable relative time label for grouping (Today / Yesterday / This Week / Older)
  String get group {
    final now = DateTime.now();
    final diff = now.difference(updatedAt);
    if (diff.inDays == 0 && updatedAt.day == now.day) return 'Today';
    if (diff.inDays <= 1) return 'Yesterday';
    if (diff.inDays <= 7) return 'This Week';
    return 'Older';
  }

  /// Short display time — same day shows HH:MM, else weekday name
  String get displayTime {
    final now = DateTime.now();
    if (updatedAt.day == now.day &&
        updatedAt.month == now.month &&
        updatedAt.year == now.year) {
      final h = updatedAt.hour.toString().padLeft(2, '0');
      final m = updatedAt.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return days[updatedAt.weekday - 1];
  }
}

/// A single chat message (from DB history)
class ChatMessageData {
  final String role;
  final String content;
  const ChatMessageData({required this.role, required this.content});

  factory ChatMessageData.fromJson(Map<String, dynamic> j) => ChatMessageData(
        role: j['role']?.toString() ?? 'user',
        content: j['content']?.toString() ?? '',
      );
}

class SessionService {
  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AuthService.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  // Separate client for chat — email tool calls can take 30-90s
  static final Dio _chatDio = Dio(
    BaseOptions(
      baseUrl: AuthService.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 120),
    ),
  );

  static Future<Options> _authOptions() async {
    final token = await TokenStorage.getAccessToken();
    return Options(headers: {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    });
  }

  // ── list ──────────────────────────────────────────────────────────────────

  static Future<List<ChatSession>> getSessions() async {
    try {
      final opts = await _authOptions();
      final res = await _dio.get('/sessions', options: opts);
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ChatSession.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── create ────────────────────────────────────────────────────────────────

  static Future<ChatSession?> createSession({
    String title = 'New Chat',
    String preview = '',
  }) async {
    try {
      final opts = await _authOptions();
      final res = await _dio.post(
        '/sessions',
        data: {'title': title, 'preview': preview},
        options: opts,
      );
      return ChatSession.fromJson(res.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ── update ────────────────────────────────────────────────────────────────

  static Future<ChatSession?> updateSession(
    String sessionId, {
    String? title,
    String? preview,
  }) async {
    try {
      final opts = await _authOptions();
      final data = <String, dynamic>{};
      if (title != null) data['title'] = title;
      if (preview != null) data['preview'] = preview;
      final res = await _dio.patch(
        '/sessions/$sessionId',
        data: data,
        options: opts,
      );
      return ChatSession.fromJson(res.data as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ── delete ────────────────────────────────────────────────────────────────

  static Future<bool> deleteSession(String sessionId) async {
    try {
      final opts = await _authOptions();
      await _dio.delete('/sessions/$sessionId', options: opts);
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── chat/message ──────────────────────────────────────────────────────────

  /// Send a message to the agent. Server manages history via session_id cache.
  static Future<String?> sendMessage({
    required String message,
    String sessionId = '',
  }) async {
    try {
      final opts = await _authOptions();
      final res = await _chatDio.post(
        '/chat/message',
        data: {
          'session_id': sessionId,
          'message': message,
        },
        options: opts,
      );
      return res.data['reply']?.toString();
    } on DioException catch (e) {
      final msg = e.response?.data?['detail']?.toString();
      return msg != null ? 'Error: $msg' : null;
    } catch (_) {
      return null;
    }
  }

  // ── fetch chat history from DB ────────────────────────────────────────────

  /// Fetch persisted chat messages for [sessionId] from the backend.
  static Future<List<ChatMessageData>> getHistory(String sessionId) async {
    try {
      final opts = await _authOptions();
      final res = await _dio.get(
        '/chat/history/$sessionId',
        options: opts,
      );
      final list = res.data as List<dynamic>;
      return list
          .map((e) => ChatMessageData.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── clear server history ──────────────────────────────────────────────────

  static Future<void> clearHistory(String sessionId) async {
    try {
      final opts = await _authOptions();
      await _dio.delete('/chat/history/$sessionId', options: opts);
    } catch (_) {}
  }
}
