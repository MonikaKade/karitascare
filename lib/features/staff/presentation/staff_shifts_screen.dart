import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/staff_task_repository.dart';

/// Displays the weekly active/inactive shift schedule for internal staff.
class StaffShiftsScreen extends StatelessWidget {
  const StaffShiftsScreen({super.key, required this.controller});

  final StaffTaskController controller;

  @override
  Widget build(BuildContext context) {
    final shifts = controller.shifts;

    return Scaffold(
      appBar: AppBar(title: const Text('Jadwal Shift Petugas')),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: shifts.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final shift = shifts[index];
          return Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              leading: CircleAvatar(
                backgroundColor: AppColors.accent,
                child: Text(
                  shift.dayName.substring(0, 3),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              title: Text(
                shift.dayName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('${shift.startTime} – ${shift.endTime} WITA'),
              trailing: StatusBadge(
                label: shift.isActive ? 'Aktif' : 'Libur',
                tone: shift.isActive ? BadgeTone.success : BadgeTone.pending,
              ),
            ),
          );
        },
      ),
    );
  }
}
