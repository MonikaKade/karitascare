import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Session-only inbox for notifications already validated against the patient
/// booking. One entry per booking keeps repeated delivery from duplicating rows.
class PatientNotificationInbox {
  PatientNotificationInbox(this.patientUid);

  final String patientUid;
  final ValueNotifier<Map<String, String>> notices =
      ValueNotifier<Map<String, String>>(<String, String>{});

  bool add({
    required String? recipientUid,
    required String? bookingId,
    required String message,
  }) {
    if (recipientUid != patientUid ||
        bookingId == null ||
        bookingId.isEmpty ||
        bookingId.contains('/') ||
        message.trim().isEmpty) {
      return false;
    }
    notices.value = {...notices.value, bookingId: message};
    return true;
  }

  void dispose() => notices.dispose();
}

class EmptyPatientNotifications extends StatelessWidget {
  const EmptyPatientNotifications({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 40, 12, 12),
    child: Column(
      children: [
        const CircleAvatar(
          radius: 44,
          backgroundColor: AppColors.surface,
          child: Icon(
            Icons.notifications_none_rounded,
            size: 44,
            color: AppColors.primary,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Belum ada notifikasi baru',
          textAlign: TextAlign.center,
          style: AppTextStyles.h2,
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Kami akan memberi tahu Anda saat ada pembaruan pesanan. '
          'Notifikasi yang diterima sebelumnya tidak tersimpan sebagai riwayat.',
          textAlign: TextAlign.center,
          style: AppTextStyles.bodyLarge.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );
}

class PatientNotificationCard extends StatelessWidget {
  const PatientNotificationCard({super.key, required this.message, this.onTap});
  final String message;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppSpacing.radiusCard);
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.sm),
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: AppSpacing.softShadow,
      ),
      child: Material(
        color: AppColors.white,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          highlightColor: AppColors.surface,
          splashColor: AppColors.accent.withValues(alpha: .4),
          child: Padding(
            padding: AppSpacing.pagePadding,
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.background,
                  child: Icon(
                    Icons.notifications_outlined,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(message, style: AppTextStyles.titleMedium),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
