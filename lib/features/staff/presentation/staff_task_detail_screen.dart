import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/staff_task_repository.dart';
import '../domain/staff_models.dart';
import 'medical_record_form_sheet.dart';

/// Detail screen for a field staff visit: patient info, map link, status actions,
/// COD payment confirmation, and Medical Record / Lab Result submission.
class StaffTaskDetailScreen extends StatelessWidget {
  const StaffTaskDetailScreen({
    super.key,
    required this.bookingId,
    required this.controller,
  });

  final String bookingId;
  final StaffTaskController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final task = controller.findById(bookingId);
        if (task == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Tugas')),
            body: const Center(child: Text('Tugas kunjungan tidak ditemukan.')),
          );
        }

        final nextActionLabel = _nextActionLabel(task);
        final needsCodConfirmation =
            task.paymentMethod == PaymentMethod.cod &&
            task.paymentStatus != PaymentStatus.paid;

        return Scaffold(
          appBar: AppBar(title: Text(task.bookingNumber)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Status & Paket Layanan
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
                            label: task.status.labelForRole(task.assignedRole),
                            tone: task.status == BookingStatus.completed
                                ? BadgeTone.success
                                : BadgeTone.primary,
                          ),
                          StatusBadge(
                            label:
                                '${task.paymentMethod.label} • ${task.paymentStatus.label}',
                            tone: task.paymentStatus == PaymentStatus.paid
                                ? BadgeTone.success
                                : BadgeTone.pending,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        task.packageName,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Total Tagihan: Rp ${_formatRupiah(task.grandTotal)}',
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Informasi Pasien & Alamat
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Informasi Pasien & Lokasi',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      _InfoRow(label: 'Nama Pasien', value: task.patientName),
                      _InfoRow(
                        label: 'No. RM RS',
                        value: task.noRmRs ?? 'Belum terdaftar',
                      ),
                      _InfoRow(label: 'Telepon / WA', value: task.patientPhone),
                      _InfoRow(
                        label: 'Alamat',
                        value:
                            '${task.fullAddress}, Kec. ${task.district} (${task.distanceFromRsKm} km)',
                      ),
                      if (task.patientNotes != null)
                        _InfoRow(label: 'Keluhan', value: task.patientNotes!),
                      if (task.prescriptionLabel != null)
                        _InfoRow(
                          label: 'Dokumen Medis',
                          value: task.prescriptionLabel!,
                        ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final uri = Uri.parse(
                            'https://www.google.com/maps/search/?api=1&query=${task.latitude},${task.longitude}',
                          );
                          final launched = await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                          if (!launched && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Tidak dapat membuka aplikasi Google Maps.',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('Buka di Peta / Maps'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Catatan Medis / Hasil Lab Tersimpan
              if (task.medicalRecord != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                task.assignedRole == UserRole.labAnalyst
                                    ? 'Hasil Lab Terunggah'
                                    : 'Catatan Tindakan Tersimpan',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const StatusBadge(
                              label: 'Tersimpan',
                              tone: BadgeTone.success,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (task.medicalRecord!.vitalSigns != null) ...[
                          Text(
                            'TD: ${task.medicalRecord!.vitalSigns!.bloodPressure} • '
                            'Nadi: ${task.medicalRecord!.vitalSigns!.heartRate} • '
                            'Suhu: ${task.medicalRecord!.vitalSigns!.temperature}°C • '
                            'SpO2: ${task.medicalRecord!.vitalSigns!.spo2}%',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 6),
                        ],
                        Text(task.medicalRecord!.clinicalNotes),
                        if (task.medicalRecord!.attachmentNames.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Lampiran: ${task.medicalRecord!.attachmentNames.join(', ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

              const SizedBox(height: 20),

              // Tombol Konfirmasi COD
              if (needsCodConfirmation) ...[
                OutlinedButton.icon(
                  onPressed: () => _confirmCodDialog(context, task),
                  icon: const Icon(Icons.payments_outlined),
                  label: const Text('Konfirmasi Terima Tunai (COD)'),
                ),
                const SizedBox(height: 12),
              ],

              // Tombol Input Catatan Medis / Unggah Hasil Lab
              OutlinedButton.icon(
                onPressed: () => _openMedicalRecordSheet(context, task),
                icon: Icon(
                  task.assignedRole == UserRole.labAnalyst
                      ? Icons.upload_file_rounded
                      : Icons.note_add_outlined,
                ),
                label: Text(
                  task.assignedRole == UserRole.labAnalyst
                      ? 'Unggah Hasil Lab'
                      : 'Input Catatan Tindakan Medis',
                ),
              ),
              const SizedBox(height: 12),

              // Tombol Update Status Bertahap
              if (nextActionLabel != null)
                ElevatedButton(
                  onPressed: () => controller.advanceTaskStatus(task.bookingId),
                  child: Text(nextActionLabel),
                ),
            ],
          ),
        );
      },
    );
  }

  String? _nextActionLabel(StaffVisitTask task) {
    switch (task.status) {
      case BookingStatus.assigned:
        return 'Menuju Lokasi';
      case BookingStatus.onTheWay:
        return task.assignedRole == UserRole.labAnalyst
            ? 'Sampel Diambil & Diproses di Lab RS'
            : 'Tiba / Mulai Tindakan';
      case BookingStatus.inProgress:
        return task.assignedRole == UserRole.labAnalyst
            ? 'Terbitkan Hasil Lab (Selesai)'
            : 'Tindakan Selesai';
      case BookingStatus.completed:
        return null;
    }
  }

  Future<void> _confirmCodDialog(
    BuildContext context,
    StaffVisitTask task,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Pembayaran COD'),
        content: Text(
          'Pastikan Anda telah menerima uang tunai sebesar Rp ${_formatRupiah(task.grandTotal)} dari ${task.patientName}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sudah Diterima'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      controller.confirmCodPayment(task.bookingId);
    }
  }

  void _openMedicalRecordSheet(BuildContext context, StaffVisitTask task) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => MedicalRecordFormSheet(
        role: task.assignedRole,
        existingRecord: task.medicalRecord,
        onSave: (entry) =>
            controller.submitMedicalRecord(task.bookingId, entry),
      ),
    );
  }

  String _formatRupiah(int amount) {
    final raw = amount.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final posFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }
    return buffer.toString();
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
