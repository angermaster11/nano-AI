import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // Backgrounds
  static const Color background    = Color(0xFFF8FAFB);
  static const Color surfaceWarm   = Color(0xFFF0F4F8);
  static const Color card          = Color(0xFFFFFFFF);

  // Brand
  static const Color primary       = Color(0xFF2563EB); // Rich indigo-blue
  static const Color primaryLight  = Color(0xFF3B82F6);
  static const Color accent        = Color(0xFF0EA5E9); // Sky-blue teal (replaces purple)
  static const Color accentLight   = Color(0xFF38BDF8);

  // Text
  static const Color textPrimary   = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textTertiary  = Color(0xFF94A3B8);

  // UI
  static const Color border        = Color(0xFFE2E8F0);
  static const Color borderLight   = Color(0xFFF1F5F9);
  static const Color inputFill     = Color(0xFFF8FAFC);
  static const Color divider       = Color(0xFFEEF2F7);

  // Status
  static const Color error         = Color(0xFFDC2626);
  static const Color success       = Color(0xFF16A34A);
  static const Color warning       = Color(0xFFD97706);

  // Chat
  static const Color userBubble    = Color(0xFF2563EB);
  static const Color aiBubble      = Color(0xFFFFFFFF);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF0EA5E9)],
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
  );

  static const LinearGradient primaryGradientVertical = LinearGradient(
    colors: [Color(0xFF2563EB), Color(0xFF0EA5E9)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient subtleGradient = LinearGradient(
    colors: [Color(0xFFEFF6FF), Color(0xFFE0F2FE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient cardGradient = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  // Shadow colors
  static const Color shadowBlue  = Color(0x1A2563EB);
  static const Color shadowDark  = Color(0x0A0F172A);
  static const Color shadowLight = Color(0x08000000);
}
