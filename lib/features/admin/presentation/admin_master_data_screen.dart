import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';

/// Hub screen for Admin master data, tariffs, promos, and staff shifts.
class AdminMasterDataScreen extends StatelessWidget {
  const AdminMasterDataScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kelola Data & Pengaturan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _MenuCard(
            icon: Icons.medical_services_outlined,
            title: 'Katalog Layanan & Paket',
            subtitle: 'Kelola tarif dasar, kode SIMRS, dan syarat resep.',
            onTap: () => context.push('/admin/master-data/packages'),
          ),
          const SizedBox(height: 12),
          _MenuCard(
            icon: Icons.local_shipping_outlined,
            title: 'Tarif Ongkir/Km & Radius Layanan',
            subtitle: 'Atur tarif ongkos kirim farmasi per km dan radius Tambolaka.',
            onTap: () => context.push('/admin/master-data/settings'),
          ),
          const SizedBox(height: 12),
          _MenuCard(
            icon: Icons.discount_outlined,
            title: 'Promo & Voucher Diskon',
            subtitle: 'Buat kode promo, atur diskon %, kuota, dan status aktif.',
            onTap: () => context.push('/admin/master-data/promos'),
          ),
          const SizedBox(height: 12),
          _MenuCard(
            icon: Icons.calendar_month_outlined,
            title: 'Akun & Jadwal Shift Petugas',
            subtitle: 'Atur jadwal dinas harian perawat, fisioterapis, analis, & kurir.',
            onTap: () => context.push('/admin/master-data/shifts'),
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  const _MenuCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppColors.accent,
          child: Icon(icon, color: AppColors.primary),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(subtitle),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppColors.primary,
        ),
      ),
    );
  }
}
