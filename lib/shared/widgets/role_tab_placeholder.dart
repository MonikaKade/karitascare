import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Shared placeholder scaffold for Fase 1 shell tabs before feature screens are built.
class RoleTabPlaceholder extends StatelessWidget {
  const RoleTabPlaceholder({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.roleBadge,
    this.onSignOut,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? roleBadge;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          if (onSignOut != null)
            IconButton(
              tooltip: 'Keluar',
              onPressed: onSignOut,
              icon: const Icon(Icons.logout_rounded),
            ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: AppColors.accent,
                    child: Icon(icon, size: 32, color: AppColors.primary),
                  ),
                  const SizedBox(height: 16),
                  if (roleBadge != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.accent,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        roleBadge!,
                        style: const TextStyle(
                          color: AppColors.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
