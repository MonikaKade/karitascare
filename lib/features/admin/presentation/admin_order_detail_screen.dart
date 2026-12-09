import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../staff/domain/staff_models.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Admin order detail screen: verify medical documents, verify QRIS payment,
/// and perform manual staff override if needed.
class AdminOrderDetailScreen extends StatelessWidget {
  const AdminOrderDetailScreen({
    super.key,
    required this.bookingId,
    required this.controller,
  });

  final String bookingId;
  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final order = controller.findOrderById(bookingId);
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Pesanan')),
            body: const Center(child: Text('Pesanan tidak ditemukan.')),
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text(order.bookingNumber)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusBadge(
                            label: order.status.label,
                            tone: order.status == AdminOrderStatus.completed
                                ? BadgeTone.success
                                : order.status == AdminOrderStatus.cancelled
                                ? BadgeTone.error
                                : BadgeTone.primary,
                          ),
                          StatusBadge(
                            label:
                                '${order.paymentMethod.label} • ${order.paymentStatus.label}',
                            tone: order.paymentStatus == PaymentStatus.paid
                                ? BadgeTone.success
                                : BadgeTone.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        order.packageName,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pasien: ${order.patientName} (No. RM: ${order.noRmRs ?? "-"})',
                      ),
                      Text('Kode SIMRS: ${order.simrsServiceCode}'),
                      if (order.assignedStaffName != null)
                        Text(
                          'Petugas Ditugaskan: ${order.assignedStaffName}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Verifikasi Dokumen Medis
              if (!order.isPrescriptionVerified &&
                  order.status == AdminOrderStatus.pendingVerification)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verifikasi Dokumen Medis',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(order.prescriptionLabel ?? 'Dokumen medis terlampir'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => controller.verifyPrescription(
                                  order.bookingId,
                                  approved: true,
                                ),
                                child: const Text('Setujui Dokumen'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => controller.verifyPrescription(
                                  order.bookingId,
                                  approved: false,
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.error,
                                  side: const BorderSide(color: AppColors.error),
                                ),
                                child: const Text('Tolak'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // Verifikasi Pembayaran QRIS
              if (order.paymentMethod == PaymentMethod.qris &&
                  order.paymentStatus != PaymentStatus.paid) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verifikasi Pembayaran QRIS',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Bukti bayar: ${order.qrisProofLabel ?? "qris_proof.jpg"}',
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () =>
                              controller.verifyQrisPayment(order.bookingId),
                          child: const Text('Konfirmasi Pembayaran QRIS Lunas'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // Manual Override Penugasan Petugas
              if (order.status != AdminOrderStatus.completed &&
                  order.status != AdminOrderStatus.cancelled) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Penugasan Manual Petugas (Override)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: controller.availableStaffNames.contains(
                                order.assignedStaffName,
                              )
                              ? order.assignedStaffName
                              : null,
                          decoration: InputDecoration(
                            labelText: 'Pilih Petugas Pengganti / Manual',
                            filled: true,
                            fillColor: AppColors.background,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          items: controller.availableStaffNames
                              .map(
                                (name) => DropdownMenuItem(
                                  value: name,
                                  child: Text(name),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              controller.assignStaffManually(
                                order.bookingId,
                                value,
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
