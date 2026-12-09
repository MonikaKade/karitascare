import 'package:flutter/material.dart';

import 'app_colors.dart';

/// 8px-grid spacing, radius, touch-target, and soft-shadow constants per DESIGN.md.
abstract final class AppSpacing {
  // Spacing grid (8px base)
  static const double xxs = 4.0;
  static const double xs = 8.0;
  static const double sm = 12.0;
  static const double md = 16.0;
  static const double lg = 24.0;
  static const double xl = 32.0;
  static const double xxl = 40.0;

  // Screen padding
  static const double screenPadding = 16.0;
  static const double screenPaddingLarge = 20.0;
  static const EdgeInsets pagePadding = EdgeInsets.all(screenPadding);
  static const EdgeInsets pagePaddingLarge = EdgeInsets.all(screenPaddingLarge);

  // Corner radii
  static const double radiusSm = 8.0;
  static const double radiusButton = 12.0;
  static const double radiusInput = 12.0;
  static const double radiusCard = 16.0;
  static const double radiusChip = 999.0;

  // Accessible touch targets for families & older users
  static const double minTouchTarget = 48.0;
  static const double primaryButtonHeight = 52.0;

  // Soft shadow (low-opacity burgundy tint, no harsh borders)
  static List<BoxShadow> get softShadow => [
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.08),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];
}
