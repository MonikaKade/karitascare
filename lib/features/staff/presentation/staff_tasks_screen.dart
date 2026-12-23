import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../pharmacist/data/pharmacist_repository.dart';
import '../../pharmacist/domain/pharmacy_models.dart';
import '../data/staff_task_repository.dart';
import '../domain/staff_models.dart';

/// Beranda Petugas Lapangan (Perawat, Fisioterapis, Analis Lab, Kurir).
class StaffTasksScreen extends StatelessWidget {
  const StaffTasksScreen({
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
    final session = authSession.currentUser;
    final role = session?.role ?? UserRole.nurse;

    final isCourier = role == UserRole.courier;

    return ListenableBuilder(
      listenable: Listenable.merge([controller, pharmacistController]),
      builder: (context, _) {
        final activeTasks = controller.activeTasksFor(role);
        final courierTasks = pharmacistController.activeCourierDeliveries;
        final activeCount =
            isCourier ? courierTasks.length : activeTasks.length;
        final completedCount = isCourier
            ? pharmacistController.completedCourierDeliveries.length
            : controller.historyTasksFor(role).length;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Tugas Hari Ini'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      role.displayName,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Halo, ${session?.fullName ?? role.displayName}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),

              // Toggle Status Ketersediaan (Tersedia / Sibuk / Libur)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status Ketersediaan',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: StaffAvailability.values.map((status) {
                          final selected = controller.availability == status;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: ChoiceChip(
                                label: Center(child: Text(status.label)),
                                selected: selected,
                                selectedColor: AppColors.primary,
                                backgroundColor: AppColors.background,
                                labelStyle: TextStyle(
                                  color: selected
                                      ? AppColors.white
                                      : AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (_) =>
                                    controller.setAvailability(status),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Ringkasan Tugas & Shift Hari Ini
              Row(
                children: [
                  Expanded(
                    child: _SummaryBox(
                      label: 'Tugas Aktif',
                      value: '$activeCount',
                      icon: Icons.assignment_turned_in_outlined,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _SummaryBox(
                      label: 'Selesai',
                      value: '$completedCount',
                      icon: Icons.check_circle_outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Card(
                child: ListTile(
                  leading: Icon(Icons.schedule, color: AppColors.primary),
                  title: Text(
                    'Shift Hari Ini',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('08:00 – 16:00 WITA • Wilayah Tambolaka'),
                  trailing: StatusBadge(
                    label: 'Aktif',
                    tone: BadgeTone.success,
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Text(
                'Daftar Penugasan Aktif',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),

              if (isCourier) ...[
                if (courierTasks.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text('Belum ada tugas pengantaran obat.'),
                      ),
                    ),
                  )
                else
                  for (final order in courierTasks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _CourierDeliveryCard(
                        order: order,
                        onTap: () =>
                            context.push('/staff/courier/${order.bookingId}'),
                        onAccept: order.status ==
                                PharmacyOrderStatus.searchingCourier
                            ? () => pharmacistController
                                .acceptCourierAssignment(order.bookingId)
                            : null,
                      ),
                    ),
              ] else if (activeTasks.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.inbox_outlined,
                          size: 40,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Belum ada tugas kunjungan aktif saat ini.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                for (final task in activeTasks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _VisitTaskCard(
                      task: task,
                      onTap: () =>
                          context.push('/staff/tasks/${task.bookingId}'),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _SummaryBox extends StatelessWidget {
  const _SummaryBox({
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
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppColors.accent,
              child: Icon(icon, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VisitTaskCard extends StatelessWidget {
  const _VisitTaskCard({required this.task, required this.onTap});

  final StaffVisitTask task;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badgeTone = switch (task.status) {
      BookingStatus.assigned => BadgeTone.pending,
      BookingStatus.onTheWay => BadgeTone.warning,
      BookingStatus.inProgress => BadgeTone.primary,
      BookingStatus.completed => BadgeTone.success,
    };

    final timeLabel =
        '${task.scheduledAt.hour.toString().padLeft(2, '0')}:${task.scheduledAt.minute.toString().padLeft(2, '0')} WITA';

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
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
                      task.bookingNumber,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge(
                    label: task.status.labelForRole(task.assignedRole),
                    tone: badgeTone,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.packageName,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${task.patientName} • $timeLabel',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${task.fullAddress} (${task.distanceFromRsKm} km)',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: StatusBadge(
                      label:
                          '${task.paymentMethod.label} • ${task.paymentStatus.label}',
                      tone: task.paymentStatus == PaymentStatus.paid
                          ? BadgeTone.success
                          : BadgeTone.pending,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CourierDeliveryCard extends StatelessWidget {
  const _CourierDeliveryCard({
    required this.order,
    required this.onTap,
    this.onAccept,
  });

  final PharmacyOrder order;
  final VoidCallback onTap;
  final VoidCallback? onAccept;

  @override
  Widget build(BuildContext context) {
    final statusTone = switch (order.status) {
      PharmacyOrderStatus.completed => BadgeTone.success,
      PharmacyOrderStatus.assigned ||
      PharmacyOrderStatus.onDelivery => BadgeTone.primary,
      _ => BadgeTone.warning,
    };

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.bookingNumber,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: StatusBadge(
                      label: order.status.label,
                      tone: statusTone,
                    ),
                  ),
                  if (onAccept != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      tooltip: 'Terima Tugas (Kurir Ditugaskan)',
                      onPressed: onAccept,
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Pengantaran Obat • ${order.patientName}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text(
                '${order.items.length} item • ${order.fullAddress} (${order.distanceFromRsKm} km)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: StatusBadge(
                      label:
                          '${order.paymentMethod.label} • ${order.paymentStatus.label}',
                      tone: order.paymentStatus == PaymentStatus.paid
                          ? BadgeTone.success
                          : BadgeTone.pending,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
