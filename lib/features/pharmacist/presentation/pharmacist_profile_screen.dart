import 'package:flutter/material.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';

/// Profil Petugas Farmasi.
class PharmacistProfileScreen extends StatelessWidget {
  const PharmacistProfileScreen({super.key, required this.authSession});

  final AuthSessionNotifier authSession;

  @override
  Widget build(BuildContext context) {
    final session = authSession.currentUser;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil Petugas Farmasi')),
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
                      Icons.local_pharmacy_rounded,
                      size: 36,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    session?.fullName ?? 'Petugas Farmasi',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  StatusBadge(
                    label: session?.role.displayName ?? 'Petugas Farmasi',
                    tone: BadgeTone.pending,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Instalasi Farmasi RS Karitas Weetabula',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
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
  }
}
