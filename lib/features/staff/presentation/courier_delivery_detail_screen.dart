import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../pharmacist/data/pharmacist_repository.dart';
import '../../pharmacist/domain/pharmacy_models.dart';
import '../domain/staff_models.dart';

/// Detail screen for RS Courier (`courier`) delivering Home Farmasi orders.
class CourierDeliveryDetailScreen extends StatelessWidget {
  const CourierDeliveryDetailScreen({
    super.key,
    required this.bookingId,
    required this.pharmacistController,
  });

  final String bookingId;
  final PharmacistController pharmacistController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: pharmacistController,
      builder: (context, _) {
        final order = pharmacistController.findById(bookingId);
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Pengantaran')),
            body: const Center(child: Text('Tugas pengantaran tidak ditemukan.')),
          );
        }

        final needsCod =
            order.paymentMethod == PaymentMethod.cod &&
            order.paymentStatus != PaymentStatus.paid;

        final (actionLabel, onAction) = switch (order.status) {
          PharmacyOrderStatus.searchingCourier => (
            'Terima Tugas (Kurir Ditugaskan)',
            () => pharmacistController.acceptCourierAssignment(order.bookingId),
          ),
          PharmacyOrderStatus.assigned => (
            'Dalam Perjalanan',
            () => pharmacistController.advanceCourierStatus(order.bookingId),
          ),
          PharmacyOrderStatus.onDelivery when needsCod => (
            'Konfirmasi Terima Tunai (COD)',
            () => _confirmCod(context, order),
          ),
          PharmacyOrderStatus.onDelivery => (
            'Pesanan Selesai',
            () => pharmacistController.advanceCourierStatus(order.bookingId),
          ),
          _ => (null, null),
        };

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
                            tone: order.status == PharmacyOrderStatus.completed
                                ? BadgeTone.success
                                : BadgeTone.warning,
                          ),
                          StatusBadge(
                            label:
                                '${order.paymentMethod.label} • ${order.paymentStatus.label}',
                            tone: order.paymentStatus == PaymentStatus.paid
                                ? BadgeTone.success
                                : BadgeTone.pending,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        order.patientName,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${order.patientPhone} • ${order.fullAddress} (${order.distanceFromRsKm} km)',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Membuka peta ke ${order.latitude}, ${order.longitude}',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.map_outlined),
                        label: const Text('Buka di Peta / Maps'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rincian Paket Obat',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      for (final item in order.items)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  '${item.itemName} (${item.quantity} ${item.unit})',
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('Rp ${_formatRupiah(item.subtotal)}'),
                            ],
                          ),
                        ),
                      const Divider(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Expanded(
                            child: Text(
                              'Total Tagihan (termasuk ongkir)',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Rp ${_formatRupiah(order.grandTotal)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              if (actionLabel != null && onAction != null)
                ElevatedButton(
                  onPressed: onAction,
                  child: Text(actionLabel),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmCod(BuildContext context, PharmacyOrder order) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Konfirmasi Pembayaran COD'),
        content: Text(
          'Pastikan Anda menerima uang tunai Rp ${_formatRupiah(order.grandTotal)} dari ${order.patientName}.',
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
    if (ok == true) {
      pharmacistController.confirmCourierCod(order.bookingId);
    }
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
