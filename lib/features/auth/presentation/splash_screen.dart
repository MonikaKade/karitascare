import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Splash screen shown while auth session is being initialized.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.favorite_rounded,
              size: 72,
              color: AppColors.accent,
            ),
            SizedBox(height: 16),
            Text(
              'KaritasCare',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                color: AppColors.white,
              ),
            ),
            SizedBox(height: 6),
            Text(
              'RS Karitas Weetabula',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
