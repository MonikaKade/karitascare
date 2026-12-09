import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../data/admin_repository.dart';

/// Manage global system settings: pharmacy rate per km, Tambolaka radius,
/// emergency & info phone numbers, and hospital QRIS asset.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _rateCtrl;
  late final TextEditingController _radiusCtrl;
  late final TextEditingController _emergencyCtrl;
  late final TextEditingController _infoCtrl;

  @override
  void initState() {
    super.initState();
    final s = widget.controller.settings;
    _rateCtrl = TextEditingController(text: s.pharmacyRatePerKm.toString());
    _radiusCtrl = TextEditingController(text: s.maxServiceRadiusKm.toString());
    _emergencyCtrl = TextEditingController(text: s.emergencyPhone);
    _infoCtrl = TextEditingController(text: s.infoPhone);
  }

  @override
  void dispose() {
    _rateCtrl.dispose();
    _radiusCtrl.dispose();
    _emergencyCtrl.dispose();
    _infoCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan Tarif & Radius')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.hospitalName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(s.hospitalAddress),
                    const SizedBox(height: 4),
                    Text(
                      'Koordinat Pusat: ${s.latitude}, ${s.longitude}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _rateCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Tarif Ongkir Farmasi per Km (Rp)',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                  ? 'Masukkan tarif valid'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _radiusCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Batas Radius Layanan Tambolaka (Km)',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              validator: (v) => (double.tryParse(v ?? '') ?? 0) <= 0
                  ? 'Masukkan radius valid'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _emergencyCtrl,
              decoration: InputDecoration(
                labelText: 'Nomor Darurat Emergency 24 Jam',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _infoCtrl,
              decoration: InputDecoration(
                labelText: 'Nomor Informasi RS',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _save,
              child: const Text('Simpan Pengaturan Sistem'),
            ),
          ],
        ),
      ),
    );
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final current = widget.controller.settings;
    widget.controller.updateSettings(
      current.copyWith(
        pharmacyRatePerKm: int.parse(_rateCtrl.text.trim()),
        maxServiceRadiusKm: double.parse(_radiusCtrl.text.trim()),
        emergencyPhone: _emergencyCtrl.text.trim(),
        infoPhone: _infoCtrl.text.trim(),
      ),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pengaturan sistem berhasil disimpan.')),
    );
  }
}
