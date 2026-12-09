import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

enum BadgeTone { success, warning, pending, error, primary }

/// Pill-shaped status badge following DESIGN.md color & contrast rules.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    required this.tone,
  });

  final String label;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      BadgeTone.success => (AppColors.success, AppColors.white, null),
      BadgeTone.warning => (AppColors.warning, AppColors.textPrimary, null),
      BadgeTone.pending => (AppColors.pending, AppColors.primary, AppColors.primary),
      BadgeTone.error => (AppColors.error, AppColors.white, null),
      BadgeTone.primary => (AppColors.primary, AppColors.white, null),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: border != null ? Border.all(color: border, width: 1) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
