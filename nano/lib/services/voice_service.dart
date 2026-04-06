import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'auth_service.dart';
import 'token_storage.dart';

/// Handles the full voice conversation loop:
///   record → upload → STT → agent → TTS stream → playback
class VoiceService {
  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: AuthService.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  static Future<Options> _authOptions() async {
    final token = await TokenStorage.getAccessToken();
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  // ── STT ────────────────────────────────────────────────────────────────────

  /// Upload [audioFile] to backend /voice/stt → returns transcript.
  static Future<String?> transcribe({
    required File audioFile,
    String sessionId = '',
  }) async {
    try {
      final opts = await _authOptions();
      final formData = FormData.fromMap({
        'audio': await MultipartFile.fromFile(
          audioFile.path,
          filename: 'recording.m4a',
        ),
        'session_id': sessionId,
      });
      final res = await _dio.post(
        '/voice/stt',
        data: formData,
        options: Options(
          headers: {
            ...?opts.headers,
          },
        ),
      );
      return res.data['transcript']?.toString();
    } catch (_) {
      return null;
    }
  }

  // ── Converse (STT + Agent in one call) ────────────────────────────────────

  /// Upload audio → returns {transcript, reply, session_id}.
  /// Null on error.
  static Future<ConverseResult?> converse({
    required File audioFile,
    String sessionId = '',
  }) async {
    try {
      final opts = await _authOptions();
      final formData = FormData.fromMap({
        'audio': await MultipartFile.fromFile(
          audioFile.path,
          filename: 'recording.m4a',
        ),
        'session_id': sessionId,
      });
      final res = await _dio.post(
        '/voice/converse',
        data: formData,
        options: Options(headers: {...?opts.headers}),
      );
      final d = res.data as Map<String, dynamic>;
      return ConverseResult(
        transcript: d['transcript']?.toString() ?? '',
        reply: d['reply']?.toString() ?? '',
        sessionId: d['session_id']?.toString() ?? sessionId,
      );
    } catch (_) {
      return null;
    }
  }

  // ── TTS ────────────────────────────────────────────────────────────────────

  /// Fetch TTS audio bytes for [text] from backend /voice/tts.
  /// Returns a temp [File] containing the mp3, or null on failure.
  static Future<File?> fetchTTSAudio({
    required String text,
    String languageCode = 'en-IN',
    String speaker = 'meera',
    double pace = 1.0,
  }) async {
    try {
      final token = await TokenStorage.getAccessToken();
      final res = await _dio.post(
        '/voice/tts',
        data: {
          'text': text,
          'language_code': languageCode,
          'speaker': speaker,
          'pace': pace,
        },
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          responseType: ResponseType.bytes,
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      final bytes = res.data as Uint8List;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/tts_${DateTime.now().millisecondsSinceEpoch}.mp3');
      await file.writeAsBytes(bytes);
      return file;
    } catch (_) {
      return null;
    }
  }

  // ── Playback ───────────────────────────────────────────────────────────────

  static AudioPlayer? _player;

  /// Play [audioFile] using just_audio.
  /// Returns a Future that completes when playback finishes (or is stopped).
  static Future<void> playAudio(File audioFile) async {
    await stopAudio();
    _player = AudioPlayer();
    await _player!.setFilePath(audioFile.path);

    // Create a completer that resolves when playback ends
    final completer = Completer<void>();

    late final StreamSubscription sub;
    sub = _player!.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed ||
          state.processingState == ProcessingState.idle) {
        if (!completer.isCompleted) completer.complete();
        sub.cancel();
      }
    });

    _player!.play();

    // Wait for playback to finish
    await completer.future;

    // Clean up
    await _player?.dispose();
    _player = null;
  }

  static Future<void> stopAudio() async {
    try {
      await _player?.stop();
      await _player?.dispose();
    } catch (_) {}
    _player = null;
  }

  static bool get isPlaying => _player?.playing ?? false;
}

class ConverseResult {
  final String transcript;
  final String reply;
  final String sessionId;
  const ConverseResult({
    required this.transcript,
    required this.reply,
    required this.sessionId,
  });
}
