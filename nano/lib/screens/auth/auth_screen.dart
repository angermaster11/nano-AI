import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/glass_card.dart';
import '../../core/widgets/nano_app_bar.dart';
import '../../services/auth_service.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  bool _isSignIn = true;
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _errorMessage;

  final _emailCtrl    = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl     = TextEditingController();

  // serverClientId is your OAuth 2.0 Web Client ID from Google Cloud Console.
  // Replace the placeholder below with your actual Web Client ID.
  // If not yet configured, Google Sign-In will be skipped gracefully.
  static const _kGoogleWebClientId = '519596741786-s1sua2nq0q2o2683aeml2plbrn6hj9ue.apps.googleusercontent.com'; // ← replace this

  final _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
    serverClientId: _kGoogleWebClientId,
  );

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  // ── Validation ─────────────────────────────────────────────────────────────

  String? _validate() {
    if (!_isSignIn && _nameCtrl.text.trim().isEmpty) {
      return 'Please enter your full name';
    }
    if (_emailCtrl.text.trim().isEmpty ||
        !_emailCtrl.text.contains('@')) {
      return 'Please enter a valid email';
    }
    if (_passwordCtrl.text.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  // ── Submit ─────────────────────────────────────────────────────────────────

  Future<void> _submit() async {
    final err = _validate();
    if (err != null) {
      setState(() => _errorMessage = err);
      return;
    }
    setState(() { _isLoading = true; _errorMessage = null; });

    String? error;
    if (_isSignIn) {
      error = await AuthService.signIn(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
    } else {
      error = await AuthService.signUp(
        fullName: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
    }

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (error != null) {
      setState(() => _errorMessage = error);
    } else {
      Navigator.pushReplacementNamed(context, '/chat');
    }
  }

  // ── Google Sign-In ─────────────────────────────────────────────────────────

  Future<void> _signInWithGoogle() async {
    // Guard: don't attempt sign-in if client ID is not configured yet
    if (_kGoogleWebClientId == 'YOUR_WEB_CLIENT_ID_HERE') {
      setState(() {
        _errorMessage =
            'Google Sign-In is not configured yet.\nAdd your Web Client ID from Google Cloud Console.';
      });
      return;
    }
    setState(() { _isGoogleLoading = true; _errorMessage = null; });
    try {
      // Step 1: native Google sign-in to get the ID token
      final account = await _googleSignIn.signIn();
      if (account == null) {
        setState(() => _isGoogleLoading = false);
        return; // user cancelled
      }
      final auth  = await account.authentication;
      final idToken = auth.idToken;

      if (idToken == null) {
        setState(() {
          _isGoogleLoading = false;
          _errorMessage = 'Google sign-in failed: no token received.';
        });
        return;
      }

      // Step 2: exchange with Supabase via your backend
      // For now, get the redirect URL and show it in a snackbar until
      // deep-link handling is configured.
      final url = await AuthService.getGoogleSignInUrl();
      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      if (url != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Open this URL to complete Google sign-in:\n$url',
                style: const TextStyle(fontSize: 12)),
            duration: const Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() => _errorMessage = 'Could not get Google sign-in URL.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isGoogleLoading = false;
        _errorMessage = 'Google sign-in error: $e';
      });
    }
  }

  // ── UI ─────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          // Top blob
          Positioned(
            top: -100,
            right: -80,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.15),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          // Bottom blob
          Positioned(
            bottom: -60,
            left: -60,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.accent.withValues(alpha: 0.10),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  const SizedBox(height: 32),

                  // Logo
                  NanoLogo(size: 72)
                      .animate()
                      .scale(duration: 500.ms, curve: Curves.easeOutBack),

                  const SizedBox(height: 32),

                  Text(
                    _isSignIn ? 'Welcome back' : 'Create account',
                    style: AppTextStyles.displayLarge,
                    textAlign: TextAlign.center,
                  ).animate().fadeIn(delay: 100.ms).slideY(begin: 0.2),

                  const SizedBox(height: 8),

                  Text(
                    _isSignIn
                        ? 'Sign in to continue to Nano AI'
                        : 'Get started with Nano AI today',
                    style: AppTextStyles.bodyMedium,
                    textAlign: TextAlign.center,
                  ).animate().fadeIn(delay: 150.ms),

                  const SizedBox(height: 36),

                  // ── Form card ───────────────────────────────────────────
                  GlassCard(
                    borderRadius: 24,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          child: _isSignIn
                              ? const SizedBox.shrink()
                              : Column(children: [
                                  _InputField(
                                    controller: _nameCtrl,
                                    hint: 'Full name',
                                    icon: Icons.person_outline_rounded,
                                  ),
                                  const SizedBox(height: 14),
                                ]),
                        ),

                        _InputField(
                          controller: _emailCtrl,
                          hint: 'Email address',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                        ),

                        const SizedBox(height: 14),

                        _InputField(
                          controller: _passwordCtrl,
                          hint: 'Password',
                          icon: Icons.lock_outline_rounded,
                          obscure: _obscurePassword,
                          suffix: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              color: AppColors.textSecondary,
                              size: 20,
                            ),
                            onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword),
                          ),
                        ),

                        // Error message
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: AppColors.error.withValues(alpha: 0.25)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.error_outline_rounded,
                                    color: AppColors.error, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorMessage!,
                                    style: AppTextStyles.bodySmall.copyWith(
                                        color: AppColors.error),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        if (_isSignIn) ...[
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () {},
                              child: Text(
                                'Forgot password?',
                                style: AppTextStyles.labelMedium.copyWith(
                                    color: AppColors.primary),
                              ),
                            ),
                          ),
                        ] else
                          const SizedBox(height: 18),

                        GradientButton(
                          label: _isSignIn ? 'Sign In' : 'Create Account',
                          onTap: _submit,
                          isLoading: _isLoading,
                        ),
                      ],
                    ),
                  ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.3),

                  const SizedBox(height: 20),

                  // ── Divider ─────────────────────────────────────────────
                  Row(
                    children: [
                      const Expanded(child: Divider()),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text('or continue with',
                            style: AppTextStyles.bodySmall),
                      ),
                      const Expanded(child: Divider()),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // ── Social buttons ──────────────────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedSocialButton(
                          label: 'Google',
                          icon: _isGoogleLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primary),
                                )
                              : const _GoogleIcon(),
                          onTap: _isGoogleLoading ? null : _signInWithGoogle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedSocialButton(
                          label: 'Phone',
                          icon: const Icon(Icons.phone_iphone_rounded,
                              size: 20, color: AppColors.textPrimary),
                          onTap: () {},
                        ),
                      ),
                    ],
                  ).animate().fadeIn(delay: 300.ms),

                  const SizedBox(height: 28),

                  // ── Switch sign-in/sign-up ──────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isSignIn
                            ? "Don't have an account? "
                            : 'Already have an account? ',
                        style: AppTextStyles.bodyMedium,
                      ),
                      GestureDetector(
                        onTap: () => setState(() {
                          _isSignIn = !_isSignIn;
                          _errorMessage = null;
                        }),
                        child: Text(
                          _isSignIn ? 'Sign Up' : 'Sign In',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscure;
  final TextInputType? keyboardType;
  final Widget? suffix;

  const _InputField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscure = false,
    this.keyboardType,
    this.suffix,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: AppTextStyles.bodyLarge,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyles.bodyMedium,
        prefixIcon: Icon(icon, size: 20, color: AppColors.textSecondary),
        suffixIcon: suffix,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _GoogleIcon extends StatelessWidget {
  const _GoogleIcon();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: 20,
      child: CustomPaint(painter: _GooglePainter()),
    );
  }
}

class _GooglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final r      = size.width / 2;
    final center = Offset(r, r);
    final colors = [
      const Color(0xFF4285F4),
      const Color(0xFFEA4335),
      const Color(0xFFFBBC05),
      const Color(0xFF34A853),
    ];
    const pi = 3.14159265;
    for (int i = 0; i < 4; i++) {
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.fill;
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..arcTo(
          Rect.fromCircle(center: center, radius: r),
          i * 90 * pi / 180,
          90 * pi / 180,
          false,
        )
        ..close();
      canvas.drawPath(path, paint);
    }
    canvas.drawCircle(center, r * 0.58, Paint()..color = Colors.white);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(center.dx, center.dy - r * 0.22, r, r * 0.44),
        const Radius.circular(2),
      ),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(_GooglePainter old) => false;
}
