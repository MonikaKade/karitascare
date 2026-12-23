import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';

/// Builds a clear Indonesian notification message for a patient booking status.
String buildPatientBookingNotificationMessage({
  required String status,
  required String packageName,
  required String fallbackLabel,
  String? totalLabel,
}) {
  final name = packageName.trim().isEmpty ? 'Pesanan' : packageName.trim();
  if (status == 'pending_patient_approval') {
    return 'Farmasi mengirim usulan rincian obat untuk $name. Perlu persetujuan Anda.';
  }
  if (status == 'waiting_payment') {
    if (totalLabel != null && totalLabel.trim().isNotEmpty) {
      return 'Tagihan $name ($totalLabel) sudah dikonfirmasi Farmasi. Silakan lakukan pembayaran.';
    }
    return 'Tagihan $name sudah dikonfirmasi Farmasi. Silakan lakukan pembayaran.';
  }
  return 'Pembaruan pesanan $name: $fallbackLabel';
}

/// Session-only inbox for notifications already validated against the patient
/// booking. One entry per booking keeps repeated delivery from duplicating rows.
class PatientNotificationInbox {
  PatientNotificationInbox(this.patientUid);

  final String patientUid;
  final ValueNotifier<Map<String, String>> notices =
      ValueNotifier<Map<String, String>>(<String, String>{});
  final Map<String, String> _knownStatuses = <String, String>{};
  bool _initialized = false;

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

  /// Syncs notifications from live Firestore booking snapshots (works on Spark
  /// without Cloud Functions). Returns newly triggered alert messages.
  List<String> syncFromBookings(
    List<Map<String, dynamic>> bookings, {
    required String Function(String status) labelForStatus,
    String Function(int amount)? formatTotal,
  }) {
    final alerts = <String>[];
    for (final row in bookings) {
      final id = row['_id'] ?? row['id'];
      final recipientUid = row['patient_uid'];
      final status = '${row['status'] ?? ''}'.trim();
      if (id is! String ||
          id.isEmpty ||
          id.contains('/') ||
          recipientUid != patientUid ||
          status.isEmpty) {
        continue;
      }
      final prev = _knownStatuses[id];
      final isActionable =
          status == 'waiting_payment' || status == 'pending_patient_approval';
      final shouldNotify = _initialized ? (prev != status) : isActionable;
      _knownStatuses[id] = status;
      if (!shouldNotify) continue;

      final pricing = row['pricing'];
      final grandTotal = pricing is Map ? pricing['grand_total'] : null;
      final totalLabel = (grandTotal is num && formatTotal != null)
          ? formatTotal(grandTotal.toInt())
          : null;
      final message = buildPatientBookingNotificationMessage(
        status: status,
        packageName: '${row['package_name'] ?? 'Pesanan'}',
        fallbackLabel: labelForStatus(status),
        totalLabel: totalLabel,
      );
      if (add(recipientUid: recipientUid, bookingId: id, message: message) &&
          _initialized) {
        alerts.add(message);
      }
    }
    _initialized = true;
    return alerts;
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
