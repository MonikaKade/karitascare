import 'package:flutter/material.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';

/// Temporary role-selector login screen so all 7 role routes can be tested in Fase 1.
/// Fida will implement the full Patient Login/Register UI here in Fase 1.3.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.authSession});

  final AuthSessionNotifier authSession;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 16),
            const Icon(
              Icons.local_hospital_rounded,
              size: 56,
              color: AppColors.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Masuk ke KaritasCare',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih peran untuk menguji Role-Based Routing (Fase 1)',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            for (final role in UserRole.values) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ElevatedButton(
                  onPressed: () => authSession.signInAsDemo(role),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: role == UserRole.patient
                        ? AppColors.accent
                        : AppColors.primary,
                    foregroundColor: role == UserRole.patient
                        ? AppColors.primary
                        : AppColors.white,
                  ),
                  child: Text('Masuk sebagai ${role.displayName}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
