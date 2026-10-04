import 'package:flutter/material.dart';

class AppColors {
  // Cinematic Black & Dark Grays
  static const Color background = Color(0xFF090A0D);
  static const Color surface = Color(0xFF13151C);
  static const Color surfaceElevated = Color(0xFF1C202B);
  static const Color surfaceLight = Color(0xFF282D3D);
  static const Color border = Color(0xFF2B3042);
  static const Color borderSubtle = Color(0xFF1D2230);

  // Cinema Red & Accent Accents
  static const Color primaryRed = Color(0xFFE50914);
  static const Color primaryRedDark = Color(0xFFB80710);
  static const Color redGlow = Color(0x66E50914);
  static const Color accentGold = Color(0xFFFFB800);
  static const Color accentCyan = Color(0xFF00E5FF);

  // Status & Utility
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);

  // Typography
  static const Color textPrimary = Color(0xFFF3F4F6);
  static const Color textSecondary = Color(0xFF9CA3AF);
  static const Color textMuted = Color(0xFF6B7280);

  // Cinema Gradients
  static const LinearGradient redGradient = LinearGradient(
    colors: [Color(0xFFE50914), Color(0xFFB20710)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkCardGradient = LinearGradient(
    colors: [Color(0xFF1C202B), Color(0xFF13151C)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient cinemaBackdropGradient = LinearGradient(
    colors: [
      Colors.transparent,
      Color(0x99090A0D),
      Color(0xFF090A0D),
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}
