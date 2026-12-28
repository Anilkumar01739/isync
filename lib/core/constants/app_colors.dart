import 'package:flutter/material.dart';

/// GK Cinema - Apple iOS Design System Colors
/// Inspired by iOS 18 / Apple TV Human Interface Guidelines
class GKColors {
  // iOS Pitch Black & Grouped Dark Backgrounds
  static const Color background = Color(0xFF000000); // Pure OLED Black
  static const Color surface = Color(0xFF1C1C1E); // iOS Secondary System Background (Grouped Table / Card)
  static const Color surfaceElevated = Color(0xFF2C2C2E); // iOS Tertiary System Background (Elevated / Modal)
  static const Color surfaceLight = Color(0xFF3A3A3C); // iOS Quaternary Fill (Inputs / Buttons)
  static const Color surfaceHover = Color(0xFF48484A);

  // iOS Frosted Glass & Translucent Surfaces
  static const Color frostedGlass = Color(0xCC1C1C1E); // 80% opacity for BackdropFilter
  static const Color frostedBar = Color(0xD9121214); // 85% opacity for Navigation / TabBar
  static const Color glassBorder = Color(0x33545458); // Subtle iOS separator

  // Apple Cinema Accent & Brand Colors
  static const Color isyncCyan = Color(0xFF00E5FF); // iSync Electric Cyan
  static const Color isyncBlue = Color(0xFF2979FF); // iSync Royal Blue
  static const Color primary = Color(0xFFFF375F); // Apple System Pink / Cinema Rose (Vibrant, high-end)
  static const Color primaryDark = Color(0xFFFF2D55);
  static const Color accent = Color(0xFF0A84FF); // Apple System Blue (Secondary interactive)
  static const Color accentIndigo = Color(0xFF5E5CE6); // Apple System Indigo
  static const Color accentGold = Color(0xFFFFD60A); // Apple System Yellow / VIP Cinema Gold
  static const Color success = Color(0xFF30D158); // Apple System Green
  static const Color warning = Color(0xFFFF9F0A); // Apple System Orange
  static const Color error = Color(0xFFFF453A); // Apple System Red

  // iOS Typography Colors
  static const Color textPrimary = Color(0xFFFFFFFF); // iOS System Label (100% White)
  static const Color textSecondary = Color(0xFF8E8E93); // iOS Secondary Label (System Gray)
  static const Color textTertiary = Color(0xFF636366); // iOS Tertiary Label
  static const Color textQuaternary = Color(0xFF48484A); // iOS Placeholder

  // UI Borders & Separators
  static const Color border = Color(0xFF38383A); // Standard iOS border
  static const Color borderSubtle = Color(0xFF2C2C2E); // Subtle grouped border
  static const Color cardBorder = Color(0xFF38383A); // iOS Card / Inset table border
  static const Color separator = Color(0x54545899); // iOS 0.5px Hairline divider

  // Contrast Text on Primary
  static const Color onPrimary = Color(0xFFFFFFFF);

  // Subdued Glows & Modern Gradients
  static const Color primaryGlow = Color(0x33FF375F);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [Color(0xFFFF375F), Color(0xFFFF5E3A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient blueGradient = LinearGradient(
    colors: [Color(0xFF0A84FF), Color(0xFF5E5CE6)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient darkCardGradient = LinearGradient(
    colors: [Color(0xFF242426), Color(0xFF1C1C1E)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  static const LinearGradient cinemaBackdropGradient = LinearGradient(
    colors: [
      Colors.transparent,
      Color(0x99000000),
      Color(0xFF000000),
    ],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );
}

/// Compatibility layer seamlessly mapping to GKColors
class AppColors {
  // Background & Surfaces
  static const Color background = GKColors.background;
  static const Color surface = GKColors.surface;
  static const Color surfaceElevated = GKColors.surfaceElevated;
  static const Color surfaceLight = GKColors.surfaceLight;
  static const Color border = GKColors.border;
  static const Color borderSubtle = GKColors.borderSubtle;

  // Brand Colors
  static const Color primaryRed = GKColors.primary;
  static const Color primaryRedDark = GKColors.primaryDark;
  static const Color redGlow = GKColors.primaryGlow;
  static const Color accentGold = GKColors.accentGold;
  static const Color accentCyan = GKColors.accent;

  // Glassmorphic & Modern UI
  static const Color glassSurface = GKColors.frostedGlass;
  static const Color glassBorder = GKColors.glassBorder;

  // Status & Utility
  static const Color success = GKColors.success;
  static const Color warning = GKColors.warning;
  static const Color error = GKColors.error;

  // Typography
  static const Color textPrimary = GKColors.textPrimary;
  static const Color textSecondary = GKColors.textSecondary;
  static const Color textMuted = GKColors.textSecondary;

  // Gradients
  static const LinearGradient redGradient = GKColors.brandGradient;
  static const LinearGradient darkCardGradient = GKColors.darkCardGradient;
  static const LinearGradient cinemaBackdropGradient = GKColors.cinemaBackdropGradient;
}
