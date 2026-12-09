import 'package:flutter/material.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/staff_task_repository.dart';

/// Profile screen for internal field staff showing role, STR/SIP, and sign out.
class StaffProfileScreen extends StatelessWidget {
  const StaffProfileScreen({
    super.key,
    required this.authSession,
    required this.controller,
  });

  final AuthSessionNotifier authSession;
  final StaffTaskController controller;

  @override
  Widget build(BuildContext context) {
    final session = authSession.currentUser;

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('Profil Petugas')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      const CircleAvatar(
                        radius: 36,
                        backgroundColor: AppColors.accent,
                        child: Icon(
                          Icons.medical_services_rounded,
                          size: 36,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        session?.fullName ?? 'Petugas RS Karitas',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      StatusBadge(
                        label: session?.role.displayName ?? '-',
                        tone: BadgeTone.pending,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'RS Karitas Weetabula • Kec. Kota Tambolaka',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: [
                    const ListTile(
                      leading: Icon(Icons.badge_outlined, color: AppColors.primary),
                      title: Text('Nomor STR / SIP'),
                      subtitle: Text('STR-5301-2026-00912 (Contoh)'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.circle_notifications_outlined,
                        color: AppColors.primary,
                      ),
                      title: const Text('Status Ketersediaan'),
                      subtitle: Text(controller.availability.label),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: authSession.signOut,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Keluar'),
              ),
            ],
          ),
        );
      },
    );
  }
}
