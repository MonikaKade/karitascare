import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

class PatientNavigation extends StatelessWidget {
  const PatientNavigation({
    super.key,
    required this.onOrders,
    required this.onProfile,
  });

  final VoidCallback onOrders;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Row(
      children: [
        _shortcut('Pesanan', Icons.receipt_long, onOrders),
        _shortcut('Profil', Icons.person_outline, onProfile),
      ],
    ),
  );

  Widget _shortcut(String label, IconData icon, VoidCallback? action) =>
      Expanded(
        child: TextButton.icon(
          onPressed: action,
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          icon: Icon(icon),
          label: Text(label, textAlign: TextAlign.center),
        ),
      );
}

class PatientOrderTabs extends StatelessWidget {
  const PatientOrderTabs({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      child: TabBar(
        padding: const EdgeInsets.all(4),
        labelPadding: const EdgeInsets.symmetric(horizontal: 4),
        dividerHeight: 0,
        indicatorSize: TabBarIndicatorSize.tab,
        indicator: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
        ),
        splashBorderRadius: BorderRadius.circular(AppSpacing.radiusButton),
        labelColor: AppColors.white,
        unselectedLabelColor: AppColors.textPrimary,
        labelStyle: AppTextStyles.bodyLarge.copyWith(
          fontWeight: FontWeight.w700,
        ),
        unselectedLabelStyle: AppTextStyles.bodyLarge,
        tabs: [
          for (final label in ['Aktif', 'Riwayat'])
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(child: Text(label, textAlign: TextAlign.center)),
            ),
        ],
      ),
    ),
  );
}
