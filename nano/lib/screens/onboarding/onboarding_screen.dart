import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/gradient_button.dart';
import '../../core/widgets/nano_app_bar.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<_OnboardingData> _pages = const [
    _OnboardingData(
      icon: Icons.auto_awesome_rounded,
      gradientColors: [Color(0xFF2563EB), Color(0xFF0EA5E9)],
      title: 'Automate Your Tasks',
      subtitle:
          'Let Nano AI handle your daily work so you can focus on what truly matters.',
    ),
    _OnboardingData(
      icon: Icons.bolt_rounded,
      gradientColors: [Color(0xFF0EA5E9), Color(0xFF06B6D4)],
      title: 'Lightning Fast AI',
      subtitle:
          'Get instant answers, generate content, and solve complex problems in seconds.',
    ),
    _OnboardingData(
      icon: Icons.mic_rounded,
      gradientColors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
      title: 'Voice & Chat',
      subtitle:
          'Talk naturally or type — Nano AI understands context and responds perfectly.',
    ),
  ];

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeInOutCubic,
      );
    } else {
      Navigator.pushReplacementNamed(context, '/auth');
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -80,
            child: _GradientBlob(
              colors: _pages[_currentPage].gradientColors,
              size: 320,
            ),
          ),
          Positioned(
            bottom: 80,
            left: -100,
            child: _GradientBlob(
              colors: _pages[_currentPage].gradientColors.reversed.toList(),
              size: 240,
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Row(
                    children: [
                      const SizedBox(width: 8),
                      NanoLogo(size: 34),
                      const SizedBox(width: 10),
                      Text('Nano AI', style: AppTextStyles.headlineMedium),
                      const Spacer(),
                      TextButton(
                        onPressed: () =>
                            Navigator.pushReplacementNamed(context, '/auth'),
                        child: Text(
                          'Skip',
                          style: AppTextStyles.bodyMedium.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    onPageChanged: (i) => setState(() => _currentPage = i),
                    itemCount: _pages.length,
                    itemBuilder: (context, index) =>
                        _OnboardingPage(data: _pages[index]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(28, 0, 28, 44),
                  child: Column(
                    children: [
                      _PageDots(
                          count: _pages.length, current: _currentPage),
                      const SizedBox(height: 28),
                      GradientButton(
                        label: _currentPage == _pages.length - 1
                            ? 'Get Started'
                            : 'Continue',
                        onTap: _nextPage,
                        icon: _currentPage == _pages.length - 1
                            ? Icons.rocket_launch_rounded
                            : Icons.arrow_forward_rounded,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _OnboardingPage extends StatelessWidget {
  final _OnboardingData data;
  const _OnboardingPage({required this.data});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 36),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Illustration
          Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 180,
                height: 180,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      data.gradientColors[0].withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              Container(
                width: 128,
                height: 128,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: data.gradientColors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: data.gradientColors[0].withValues(alpha: 0.30),
                      blurRadius: 40,
                      offset: const Offset(0, 16),
                      spreadRadius: -4,
                    ),
                  ],
                ),
                child: Icon(data.icon, color: Colors.white, size: 52),
              ),
            ],
          )
              .animate()
              .scale(
                  duration: 600.ms,
                  curve: Curves.easeOutBack,
                  begin: const Offset(0.7, 0.7))
              .fadeIn(),

          const SizedBox(height: 52),

          Text(
            data.title,
            style: AppTextStyles.displayMedium,
            textAlign: TextAlign.center,
          )
              .animate()
              .slideY(begin: 0.25, duration: 500.ms, curve: Curves.easeOut)
              .fadeIn(delay: 100.ms),

          const SizedBox(height: 16),

          Text(
            data.subtitle,
            style: AppTextStyles.bodyLarge
                .copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          )
              .animate()
              .slideY(begin: 0.2, duration: 500.ms, curve: Curves.easeOut)
              .fadeIn(delay: 180.ms),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _PageDots extends StatelessWidget {
  final int count;
  final int current;
  const _PageDots({required this.count, required this.current});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: isActive ? 22 : 7,
          height: 7,
          decoration: BoxDecoration(
            gradient: isActive ? AppColors.primaryGradient : null,
            color: isActive ? null : AppColors.border,
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _GradientBlob extends StatelessWidget {
  final List<Color> colors;
  final double size;
  const _GradientBlob({required this.colors, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            colors[0].withValues(alpha: 0.13),
            colors[1].withValues(alpha: 0.04),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _OnboardingData {
  final IconData icon;
  final List<Color> gradientColors;
  final String title;
  final String subtitle;
  const _OnboardingData({
    required this.icon,
    required this.gradientColors,
    required this.title,
    required this.subtitle,
  });
}
