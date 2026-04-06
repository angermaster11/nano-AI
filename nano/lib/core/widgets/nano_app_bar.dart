import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

class NanoAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final List<Widget>? actions;
  final Widget? leading;
  final bool showLogo;

  const NanoAppBar({
    super.key,
    this.title = 'Nano AI',
    this.actions,
    this.leading,
    this.showLogo = true,
  });

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.background,
      leading: leading,
      titleSpacing: leading == null ? 20 : 0,
      title: showLogo
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                NanoLogo(size: 30),
                const SizedBox(width: 9),
                Text(title, style: AppTextStyles.headlineMedium),
              ],
            )
          : Text(title, style: AppTextStyles.headlineMedium),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

class NanoLogo extends StatelessWidget {
  final double size;
  final double? borderRadius;
  const NanoLogo({super.key, this.size = 32, this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final br = borderRadius ?? size * 0.3;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.primaryGradient,
        borderRadius: BorderRadius.circular(br),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
            spreadRadius: -2,
          ),
        ],
      ),
      child: Center(
        child: Icon(
          Icons.auto_awesome_rounded,
          color: Colors.white,
          size: size * 0.52,
        ),
      ),
    );
  }
}

class OutlinedSocialButton extends StatelessWidget {
  final String label;
  final Widget icon;
  final VoidCallback? onTap;

  const OutlinedSocialButton({
    super.key,
    required this.label,
    required this.icon,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadowDark,
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icon,
            const SizedBox(width: 9),
            Text(label, style: AppTextStyles.titleMedium),
          ],
        ),
      ),
    );
  }
}
