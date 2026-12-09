import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../pharmacist/data/pharmacist_repository.dart';
import '../data/staff_task_repository.dart';

/// Displays completed visits (or completed pharmacy deliveries for RS Courier).
class StaffHistoryScreen extends StatelessWidget {
  const StaffHistoryScreen({
    super.key,
    required this.authSession,
    required this.controller,
    required this.pharmacistController,
  });

  final AuthSessionNotifier authSession;
  final StaffTaskController controller;
  final PharmacistController pharmacistController;

  @override
  Widget build(BuildContext context) {
    final role = authSession.currentUser?.role ?? UserRole.nurse;
    final isCourier = role == UserRole.courier;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, pharmacistController]),
      builder: (context, _) {
        if (isCourier) {
          final deliveries = pharmacistController.completedCourierDeliveries;
          return Scaffold(
            appBar: AppBar(title: const Text('Riwayat Pengantaran')),
            body: deliveries.isEmpty
                ? const Center(
                    child: Text('Belum ada riwayat pengantaran obat.'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: deliveries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final order = deliveries[index];
                      return Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(16),
                          onTap: () =>
                              context.push('/staff/courier/${order.bookingId}'),
                          title: Text(
                            order.patientName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${order.bookingNumber} • ${order.fullAddress}',
                          ),
                          trailing: const StatusBadge(
                            label: 'Obat Diterima',
                            tone: BadgeTone.success,
                          ),
                        ),
                      );
                    },
                  ),
          );
        }

        final history = controller.historyTasksFor(role);
        return Scaffold(
          appBar: AppBar(title: const Text('Riwayat Kunjungan')),
          body: history.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Belum ada riwayat kunjungan yang selesai.'),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: history.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final task = history[index];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(16),
                        onTap: () =>
                            context.push('/staff/tasks/${task.bookingId}'),
                        title: Text(
                          task.packageName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${task.bookingNumber} • ${task.patientName}'),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  const StatusBadge(
                                    label: 'Selesai',
                                    tone: BadgeTone.success,
                                  ),
                                  StatusBadge(
                                    label: task.medicalRecord != null
                                        ? 'Catatan Medis Tersimpan'
                                        : 'Belum Ada Catatan',
                                    tone: task.medicalRecord != null
                                        ? BadgeTone.primary
                                        : BadgeTone.warning,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.primary,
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
