import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/pharmacist_repository.dart';
import '../domain/pharmacy_models.dart';

/// Tab penyiapan paket obat & pemicu auto-matching Pengantar Obat RS.
class PharmacistReadyScreen extends StatelessWidget {
  const PharmacistReadyScreen({super.key, required this.controller});

  final PharmacistController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final orders = controller.readyToShipOrders;

        return Scaffold(
          appBar: AppBar(title: const Text('Siap Dikemas & Kirim')),
          body: orders.isEmpty
              ? const Center(
                  child: Text('Belum ada paket obat yang siap dikemas.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: orders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    final canDispatch =
                        order.status == PharmacyOrderStatus.readyToPack;

                    return Card(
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
                                    order.bookingNumber,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusBadge(
                                  label: order.status.label,
                                  tone: canDispatch
                                      ? BadgeTone.primary
                                      : BadgeTone.warning,
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              order.patientName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${order.items.length} item obat • ${order.fullAddress}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (order.courierName != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Pengantar: ${order.courierName}',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (canDispatch)
                              ElevatedButton.icon(
                                onPressed: () => controller
                                    .markReadyAndFindCourier(order.bookingId),
                                icon: const Icon(Icons.local_shipping_outlined),
                                label: const Text(
                                  'Paket Siap — Cari Pengantar Obat RS',
                                ),
                              )
                            else
                              OutlinedButton(
                                onPressed: () => context.push(
                                  '/pharmacist/orders/${order.bookingId}',
                                ),
                                child: const Text('Lihat Detail Pesanan'),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }
}
