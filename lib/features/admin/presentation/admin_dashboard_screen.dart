import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../staff/domain/staff_models.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Dashboard Admin Home Care RS Karitas Weetabula.
class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({
    super.key,
    required this.authSession,
    required this.controller,
  });

  final AuthSessionNotifier authSession;
  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final verificationQueue = controller.orders
            .where(
              (o) =>
                  o.status == AdminOrderStatus.pendingVerification ||
                  o.paymentStatus == PaymentStatus.pendingCheck,
            )
            .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('Dashboard Admin'),
            actions: [
              IconButton(
                tooltip: 'Keluar',
                onPressed: authSession.signOut,
                icon: const Icon(Icons.logout_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Ringkasan Operasional',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KpiCard(
                      label: 'Pesanan Aktif',
                      value: '${controller.activeOrderCount}',
                      icon: Icons.pending_actions_rounded,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'Perlu Verifikasi',
                      value: '${controller.pendingVerificationCount}',
                      icon: Icons.verified_user_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _KpiCard(
                      label: 'Petugas Aktif',
                      value: '${controller.availableStaffNames.length}',
                      icon: Icons.medical_information_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _KpiCard(
                      label: 'Pendapatan Lunas',
                      value: 'Rp ${_formatRupiah(controller.totalRevenuePaid)}',
                      icon: Icons.payments_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              Text(
                'Pesanan per 4 Pilar Layanan',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      _PillarRow(
                        label: 'Home Care Keperawatan',
                        count: controller.orders
                            .where((o) => o.categoryId == 'keperawatan')
                            .length,
                      ),
                      _PillarRow(
                        label: 'Home Fisioterapi',
                        count: controller.orders
                            .where((o) => o.categoryId == 'fisioterapi')
                            .length,
                      ),
                      _PillarRow(
                        label: 'Home Farmasi',
                        count: controller.orders
                            .where((o) => o.categoryId == 'farmasi')
                            .length,
                      ),
                      _PillarRow(
                        label: 'Home Lab',
                        count: controller.orders
                            .where((o) => o.categoryId == 'lab')
                            .length,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Antrean Verifikasi Dokumen & QRIS',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              if (verificationQueue.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('Semua dokumen & pembayaran sudah terverifikasi.'),
                  ),
                )
              else
                for (final order in verificationQueue)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        onTap: () =>
                            context.push('/admin/orders/${order.bookingId}'),
                        title: Text(
                          '${order.packageName} • ${order.patientName}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (!order.isPrescriptionVerified)
                                const StatusBadge(
                                  label: 'Verifikasi Resep',
                                  tone: BadgeTone.pending,
                                ),
                              if (order.paymentStatus ==
                                  PaymentStatus.pendingCheck)
                                const StatusBadge(
                                  label: 'Cek Bukti QRIS',
                                  tone: BadgeTone.warning,
                                ),
                            ],
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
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

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class _PillarRow extends StatelessWidget {
  const _PillarRow({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 8),
          Text(
            '$count pesanan',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
