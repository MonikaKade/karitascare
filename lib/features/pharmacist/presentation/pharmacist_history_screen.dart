import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/status_badge.dart';
import '../data/pharmacist_repository.dart';
import '../domain/pharmacy_models.dart';

/// Riwayat pesanan Home Farmasi (selesai & ditolak).
class PharmacistHistoryScreen extends StatelessWidget {
  const PharmacistHistoryScreen({super.key, required this.controller});

  final PharmacistController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final history = controller.historyOrders;

        return Scaffold(
          appBar: AppBar(title: const Text('Riwayat Farmasi')),
          body: history.isEmpty
              ? const Center(child: Text('Belum ada riwayat pesanan farmasi.'))
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final order = history[index];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        onTap: () => context.push(
                          '/pharmacist/orders/${order.bookingId}',
                        ),
                        title: Text(
                          order.patientName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${order.bookingNumber} • ${order.patientType.label}',
                        ),
                        trailing: StatusBadge(
                          label: order.status.label,
                          tone: order.status == PharmacyOrderStatus.completed
                              ? BadgeTone.success
                              : BadgeTone.error,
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
