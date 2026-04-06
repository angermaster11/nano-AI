import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/widgets/gradient_button.dart';
import '../../services/auth_service.dart';
import '../../services/profile_service.dart';

/// Shows as a modal bottom sheet from the chat screen avatar tap.
class ProfileSheet extends StatefulWidget {
  final ScrollController? scrollController;
  const ProfileSheet({super.key, this.scrollController});

  /// Call this from any screen to open the sheet.
  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 1.0,
        minChildSize: 0.5,
        maxChildSize: 1.0,
        builder: (_, scrollController) => ProfileSheet(scrollController: scrollController),
      ),
    );
  }

  @override
  State<ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<ProfileSheet> {
  UserProfileData? _profile;
  bool _loading = true;
  bool _editing = false;
  bool _saving = false;
  String? _error;

  late TextEditingController _nameCtrl;
  late TextEditingController _bioCtrl;
  late TextEditingController _phoneCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl  = TextEditingController();
    _bioCtrl   = TextEditingController();
    _phoneCtrl = TextEditingController();
    _loadProfile();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _bioCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final profile = await ProfileService.getProfile();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _loading = false;
      if (profile != null) {
        _nameCtrl.text  = profile.fullName;
        _bioCtrl.text   = profile.bio ?? '';
        _phoneCtrl.text = profile.phone ?? '';
      }
    });
  }

  Future<void> _save() async {
    if (_profile == null) return;
    setState(() { _saving = true; _error = null; });

    final err = await ProfileService.updateProfile(
      fullName: _nameCtrl.text.trim(),
      bio:      _bioCtrl.text.trim(),
      phone:    _phoneCtrl.text.trim(),
    );

    if (!mounted) return;
    if (err != null) {
      setState(() { _saving = false; _error = err; });
    } else {
      setState(() {
        _saving  = false;
        _editing = false;
        _profile = _profile!.copyWith(
          fullName: _nameCtrl.text.trim(),
          bio:      _bioCtrl.text.trim(),
          phone:    _phoneCtrl.text.trim(),
        );
      });
    }
  }

  Future<void> _logout(BuildContext ctx) async {
    // Capture navigator BEFORE popping — the sheet context becomes invalid
    // once it's removed from the tree.
    final navigator = Navigator.of(ctx, rootNavigator: true);
    Navigator.pop(ctx); // close sheet
    await AuthService.signOut();
    navigator.pushNamedAndRemoveUntil('/auth', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final sw = MediaQuery.of(context).size.width;

    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFB),
      ),
      child: SafeArea(
        child: Column(
        children: [
          const SizedBox(height: 8),

          // Title bar
          Padding(
            padding: EdgeInsets.symmetric(horizontal: sw * 0.05),
            child: Row(
              children: [
                Text('Profile', style: AppTextStyles.displayMedium),
                const Spacer(),
                if (!_loading)
                  TextButton.icon(
                    onPressed: () {
                      if (_editing) {
                        _save();
                      } else {
                        setState(() { _editing = true; _error = null; });
                      }
                    },
                    icon: Icon(
                      _editing ? Icons.check_rounded : Icons.edit_rounded,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      _editing ? 'Save' : 'Edit',
                      style: AppTextStyles.labelMedium
                          .copyWith(color: AppColors.primary),
                    ),
                  ),
              ],
            ),
          ),

          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2.5))
                : SingleChildScrollView(
                    controller: widget.scrollController ?? ScrollController(),
                    padding: EdgeInsets.symmetric(
                        horizontal: sw * 0.06, vertical: 12),
                    child: Column(
                      children: [
                        // ── Avatar ────────────────────────────────────────
                        Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            Container(
                              width: sw * 0.24,
                              height: sw * 0.24,
                              decoration: BoxDecoration(
                                gradient: AppColors.primaryGradient,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary
                                        .withValues(alpha: 0.25),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  _profile?.fullName.isNotEmpty == true
                                      ? _profile!.fullName[0].toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: sw * 0.09,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            if (_editing)
                              Container(
                                width: sw * 0.08,
                                height: sw * 0.08,
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                      color: Colors.white, width: 2),
                                ),
                                child: const Icon(Icons.camera_alt_rounded,
                                    color: Colors.white, size: 14),
                              ),
                          ],
                        ).animate().scale(
                            duration: 400.ms, curve: Curves.easeOutBack),

                        const SizedBox(height: 20),

                        // Email badge
                        if (_profile?.email != null)
                          Container(
                            padding: EdgeInsets.symmetric(
                                horizontal: sw * 0.04, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_rounded,
                                    size: 14, color: AppColors.primary),
                                const SizedBox(width: 6),
                                Text(
                                  _profile!.email,
                                  style: AppTextStyles.bodySmall.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),

                        const SizedBox(height: 24),

                        // ── Fields ────────────────────────────────────────
                        _ProfileField(
                          label: 'Full Name',
                          icon: Icons.person_outline_rounded,
                          controller: _nameCtrl,
                          editing: _editing,
                          hint: 'Your name',
                        ),
                        const SizedBox(height: 14),

                        _ProfileField(
                          label: 'About Me',
                          icon: Icons.info_outline_rounded,
                          controller: _bioCtrl,
                          editing: _editing,
                          hint: 'Tell something about yourself...',
                          maxLines: 3,
                        ),
                        const SizedBox(height: 14),

                        _ProfileField(
                          label: 'Phone',
                          icon: Icons.phone_outlined,
                          controller: _phoneCtrl,
                          editing: _editing,
                          hint: '+91 XXXXX XXXXX',
                          keyboardType: TextInputType.phone,
                        ),

                        // Error
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color:
                                      AppColors.error.withValues(alpha: 0.25)),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.error_outline_rounded,
                                    color: AppColors.error, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(_error!,
                                      style: AppTextStyles.bodySmall
                                          .copyWith(color: AppColors.error)),
                                ),
                              ],
                            ),
                          ),
                        ],

                        if (_editing) ...[
                          const SizedBox(height: 16),
                          GradientButton(
                            label: 'Save Changes',
                            onTap: _save,
                            isLoading: _saving,
                            icon: Icons.check_rounded,
                          ),
                        ],

                        const SizedBox(height: 32),

                        // ── Danger zone ───────────────────────────────────
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Column(
                            children: [
                              _ActionTile(
                                icon: Icons.notifications_outlined,
                                label: 'Notifications',
                                onTap: () {},
                              ),
                              Divider(height: 1, color: AppColors.border),
                              _ActionTile(
                                icon: Icons.lock_outline_rounded,
                                label: 'Change Password',
                                onTap: () {},
                              ),
                              Divider(height: 1, color: AppColors.border),
                              _ActionTile(
                                icon: Icons.logout_rounded,
                                label: 'Sign Out',
                                color: AppColors.error,
                                onTap: () => _logout(context),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
          ),
        ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _ProfileField extends StatelessWidget {
  final String label;
  final IconData icon;
  final TextEditingController controller;
  final bool editing;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;

  const _ProfileField({
    required this.label,
    required this.icon,
    required this.controller,
    required this.editing,
    required this.hint,
    this.maxLines = 1,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: editing ? AppColors.primary.withValues(alpha: 0.4) : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 5),
              Text(label,
                  style: AppTextStyles.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500)),
            ],
          ),
          TextField(
            controller: controller,
            enabled: editing,
            maxLines: maxLines,
            keyboardType: keyboardType,
            style: AppTextStyles.bodyLarge
                .copyWith(color: AppColors.textPrimary),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle:
                  AppTextStyles.bodyMedium.copyWith(color: AppColors.border),
              border: InputBorder.none,
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 6),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? color;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textPrimary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: c),
            const SizedBox(width: 12),
            Text(label,
                style: AppTextStyles.bodyLarge.copyWith(
                    color: c, fontWeight: FontWeight.w500)),
            const Spacer(),
            if (color == null)
              Icon(Icons.chevron_right_rounded,
                  size: 18, color: AppColors.textSecondary),
          ],
        ),
      ),
    );
  }
}
