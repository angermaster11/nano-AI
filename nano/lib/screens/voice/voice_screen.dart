import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../services/voice_service.dart';

/// States of the voice conversation loop
enum _VoiceState {
  idle,        // waiting for user to tap
  recording,   // mic is active
  processing,  // STT + agent running
  speaking,    // TTS audio playing
}

class VoiceScreen extends StatefulWidget {
  const VoiceScreen({super.key});

  @override
  State<VoiceScreen> createState() => _VoiceScreenState();
}

class _VoiceScreenState extends State<VoiceScreen>
    with TickerProviderStateMixin {
  // ── state ──────────────────────────────────────────────────────────────────
  _VoiceState _voiceState = _VoiceState.idle;
  String _statusText = 'Tap to speak';
  String? _error;
  String _sessionId = '';
  final List<_Turn> _turns = [];
  bool _continuousMode = true; // auto-listen after AI speaks
  final ScrollController _scrollCtrl = ScrollController();

  // ── audio ──────────────────────────────────────────────────────────────────
  final AudioRecorder _recorder = AudioRecorder();

  // ── animations ─────────────────────────────────────────────────────────────
  late AnimationController _pulseCtrl;
  late AnimationController _waveCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _requestPermission();
  }

  Future<void> _requestPermission() async {
    await Permission.microphone.request();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _waveCtrl.dispose();
    _scrollCtrl.dispose();
    _recorder.dispose();
    VoiceService.stopAudio();
    super.dispose();
  }

  // ── recording ──────────────────────────────────────────────────────────────

  Future<void> _startRecording() async {
    if (!await Permission.microphone.isGranted) {
      final r = await Permission.microphone.request();
      if (!r.isGranted) { _setError('Microphone permission denied'); return; }
    }
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 64000,
      ),
      path: path,
    );
    _setVoiceState(_VoiceState.recording, 'Listening...');
    _waveCtrl.repeat(reverse: true);
  }

  Future<void> _stopAndProcess() async {
    _waveCtrl.stop();
    final path = await _recorder.stop();
    if (path == null || !mounted) return;

    _setVoiceState(_VoiceState.processing, 'Thinking...');

    // STT + Agent
    final result = await VoiceService.converse(
      audioFile: File(path),
      sessionId: _sessionId,
    );
    if (!mounted) return;

    if (result == null) {
      _setError('Could not understand. Please try again.');
      return;
    }
    if (_sessionId.isEmpty) _sessionId = result.sessionId;

    setState(() {
      _turns.add(_Turn(user: result.transcript, ai: result.reply));
      _error = null;
    });
    _scrollToBottom();

    // TTS playback — await until finished
    _setVoiceState(_VoiceState.speaking, 'Speaking...');
    final ttsFile = await VoiceService.fetchTTSAudio(
      text: result.reply,
      languageCode: 'en-IN',
    );
    if (!mounted) return;

    if (ttsFile != null) {
      await VoiceService.playAudio(ttsFile); // awaits until playback completes
    }
    if (!mounted) return;

    // Continuous mode: auto-start recording again for hands-free conversation
    if (_continuousMode && _voiceState == _VoiceState.speaking) {
      _startRecording();
    } else {
      _setVoiceState(_VoiceState.idle, 'Tap to speak');
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _onMicTap() {
    switch (_voiceState) {
      case _VoiceState.idle:      _startRecording(); break;
      case _VoiceState.recording: _stopAndProcess(); break;
      case _VoiceState.speaking:
        // User tapped while AI is speaking — stop audio & don't auto-restart
        VoiceService.stopAudio();
        _setVoiceState(_VoiceState.idle, 'Tap to speak');
        break;
      case _VoiceState.processing: break;
    }
  }

  void _setVoiceState(_VoiceState s, String text) {
    if (!mounted) return;
    setState(() { _voiceState = s; _statusText = text; _error = null; });
  }

  void _setError(String msg) {
    if (!mounted) return;
    setState(() {
      _voiceState = _VoiceState.idle;
      _statusText = 'Tap to speak';
      _error = msg;
    });
  }

  bool get _isActive =>
      _voiceState == _VoiceState.recording ||
      _voiceState == _VoiceState.speaking;

  void _copyText(String text) {
    Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
            SizedBox(width: 8),
            Text('Copied to clipboard'),
          ],
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: AppColors.textPrimary,
        duration: const Duration(seconds: 2),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  Color get _micColor {
    switch (_voiceState) {
      case _VoiceState.recording:  return AppColors.error;
      case _VoiceState.speaking:   return AppColors.accent;
      case _VoiceState.processing: return AppColors.primary.withValues(alpha: 0.5);
      case _VoiceState.idle:       return AppColors.primary;
    }
  }

  IconData get _micIcon {
    switch (_voiceState) {
      case _VoiceState.recording:  return Icons.stop_rounded;
      case _VoiceState.speaking:   return Icons.volume_up_rounded;
      case _VoiceState.processing: return Icons.hourglass_top_rounded;
      case _VoiceState.idle:       return Icons.mic_rounded;
    }
  }

  // ── build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned(top: -100, left: -60,
              child: _AnimatedBlob(controller: _pulseCtrl, color: AppColors.primary, size: 300)),
          Positioned(bottom: -80, right: -60,
              child: _AnimatedBlob(controller: _pulseCtrl, color: AppColors.accent, size: 240)),
          SafeArea(
            child: Column(
              children: [
                _buildTopBar(context),
                Expanded(child: _buildHistory()),
                _buildStatusArea(),
                const SizedBox(height: 20),
                _buildMicButton(),
                const SizedBox(height: 16),
                AnimatedOpacity(
                  opacity: _voiceState == _VoiceState.recording ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 300),
                  child: _WaveBars(controller: _waveCtrl),
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: AppColors.textPrimary, size: 20),
            onPressed: () => Navigator.pop(context),
          ),
          const Spacer(),
          Text('Voice Assistant', style: AppTextStyles.titleMedium),
          const Spacer(),
          // Continuous mode toggle
          IconButton(
            tooltip: _continuousMode ? 'Continuous: ON' : 'Continuous: OFF',
            icon: Icon(
              _continuousMode ? Icons.loop_rounded : Icons.arrow_forward_rounded,
              color: _continuousMode ? AppColors.primary : AppColors.textSecondary,
              size: 20,
            ),
            onPressed: () => setState(() => _continuousMode = !_continuousMode),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded,
                color: AppColors.textSecondary, size: 20),
            onPressed: _turns.isEmpty
                ? null
                : () => setState(() => _turns.clear()),
          ),
        ],
      ),
    );
  }

  Widget _buildHistory() {
    if (_turns.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.record_voice_over_outlined,
                size: 52,
                color: AppColors.textSecondary.withValues(alpha: 0.35)),
            const SizedBox(height: 12),
            Text('Start a conversation',
                style: AppTextStyles.bodyMedium
                    .copyWith(color: AppColors.textSecondary)),
          ],
        ),
      );
    }
    return ListView.builder(
      controller: _scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      itemCount: _turns.length,
      itemBuilder: (ctx, i) {
        final t = _turns[i];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: GestureDetector(
                onLongPress: () => _copyText(t.user),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 6, left: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: AppColors.primaryGradient,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: SelectableText(t.user,
                      style: AppTextStyles.bodyMedium.copyWith(color: Colors.white)),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                onLongPress: () => _copyText(t.ai),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 14, right: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(t.ai,
                          style: AppTextStyles.bodyMedium
                              .copyWith(color: AppColors.textPrimary)),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () => _copyText(t.ai),
                        child: const Icon(Icons.copy_rounded,
                            size: 14, color: AppColors.textTertiary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ).animate().fadeIn(duration: 300.ms);
      },
    );
  }

  Widget _buildStatusArea() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: _error != null
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.error.withValues(alpha: 0.25)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, color: AppColors.error, size: 16),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(_error!,
                        style: AppTextStyles.bodySmall.copyWith(color: AppColors.error)),
                  ),
                ],
              ),
            )
          : AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _statusText,
                key: ValueKey(_statusText),
                style: AppTextStyles.headlineLarge.copyWith(
                  color: _voiceState == _VoiceState.idle
                      ? AppColors.textSecondary
                      : AppColors.primary,
                ),
                textAlign: TextAlign.center,
              ),
            ),
    );
  }

  Widget _buildMicButton() {
    final isProcessing = _voiceState == _VoiceState.processing;
    return GestureDetector(
      onTap: isProcessing ? null : _onMicTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (_isActive)
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, child) => Container(
                width: 160 + (_pulseCtrl.value * 40),
                height: 160 + (_pulseCtrl.value * 40),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _micColor.withValues(alpha: 0.08 * (1 - _pulseCtrl.value)),
                ),
              ),
            ),
          if (_isActive)
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (_, child) => Container(
                width: 140 + (_pulseCtrl.value * 20),
                height: 140 + (_pulseCtrl.value * 20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _micColor.withValues(alpha: 0.12 * (1 - _pulseCtrl.value)),
                ),
              ),
            ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [_micColor, _micColor.withValues(alpha: 0.75)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: _micColor.withValues(alpha: _isActive ? 0.50 : 0.30),
                  blurRadius: _isActive ? 40 : 20,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: isProcessing
                ? const Center(
                    child: SizedBox(
                      width: 36, height: 36,
                      child: CircularProgressIndicator(
                          strokeWidth: 3, color: Colors.white),
                    ),
                  )
                : Icon(_micIcon, color: Colors.white, size: 48),
          ),
        ],
      ),
    );
  }
}

// ── Data ─────────────────────────────────────────────────────────────────────

class _Turn {
  final String user;
  final String ai;
  const _Turn({required this.user, required this.ai});
}

// ── Supporting widgets ────────────────────────────────────────────────────────

class _WaveBars extends StatelessWidget {
  final AnimationController controller;
  const _WaveBars({required this.controller});

  @override
  Widget build(BuildContext context) {
    final heights = [18.0, 32.0, 48.0, 36.0, 22.0, 40.0, 28.0, 44.0, 20.0];
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(heights.length, (i) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              final offset = (i % 3) * 0.33;
              final animVal = (controller.value + offset) % 1.0;
              final h = heights[i] *
                  (0.5 + 0.5 * (1 - (animVal - 0.5).abs() * 2).clamp(0.0, 1.0));
              return AnimatedContainer(
                duration: const Duration(milliseconds: 80),
                width: 5,
                height: h,
                decoration: BoxDecoration(
                  gradient: AppColors.primaryGradient,
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            },
          ),
        );
      }),
    );
  }
}

class _AnimatedBlob extends StatelessWidget {
  final AnimationController controller;
  final Color color;
  final double size;

  const _AnimatedBlob(
      {required this.controller, required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Container(
        width: size + controller.value * 40,
        height: size + controller.value * 40,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.12),
              color.withValues(alpha: 0.04),
              Colors.transparent,
            ],
          ),
        ),
      ),
    );
  }
}
