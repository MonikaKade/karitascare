import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Manage service packages, base prices, SIMRS codes, and prescription flags.
class AdminPackagesScreen extends StatelessWidget {
  const AdminPackagesScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final packages = controller.packages;
        return Scaffold(
          appBar: AppBar(title: const Text('Kelola Paket Layanan')),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            onPressed: () => _showPackageDialog(context),
            icon: const Icon(Icons.add),
            label: const Text('Tambah Paket'),
          ),
          body: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: packages.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final pkg = packages[index];
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '${pkg.categoryName} • ${pkg.simrsServiceCode}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Switch(
                            value: pkg.isActive,
                            activeThumbColor: AppColors.primary,
                            onChanged: (_) =>
                                controller.togglePackageActive(pkg.packageId),
                          ),
                        ],
                      ),
                      Text(
                        pkg.packageName,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text('Tarif Dasar: Rp ${pkg.basePrice}'),
                      const SizedBox(height: 8),
                      StatusBadge(
                        label: pkg.requiresPrescription
                            ? 'Wajib Resep / Pengantar'
                            : 'Tanpa Resep',
                        tone: pkg.requiresPrescription
                            ? BadgeTone.pending
                            : BadgeTone.success,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showPackageDialog(BuildContext context) async {
    final pkg = await showDialog<AdminServicePackage>(
      context: context,
      builder: (context) => const _AddPackageDialog(),
    );
    if (pkg != null) {
      controller.savePackage(pkg);
    }
  }
}

class _AddPackageDialog extends StatefulWidget {
  const _AddPackageDialog();

  @override
  State<_AddPackageDialog> createState() => _AddPackageDialogState();
}

class _AddPackageDialogState extends State<_AddPackageDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  bool _requiresPrescription = true;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Paket Layanan'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Paket'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(labelText: 'Kode SIMRS'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Tarif Dasar (Rp)'),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                    ? 'Masukkan tarif valid'
                    : null,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Wajib Resep Dokter'),
                value: _requiresPrescription,
                onChanged: (val) => setState(() => _requiresPrescription = val),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              AdminServicePackage(
                packageId: 'pkg-${DateTime.now().millisecondsSinceEpoch}',
                categoryId: 'keperawatan',
                categoryName: 'Home Care Keperawatan',
                simrsServiceCode: _codeCtrl.text.trim(),
                packageName: _nameCtrl.text.trim(),
                description: 'Paket layanan Home Care RS Karitas Weetabula.',
                basePrice: int.parse(_priceCtrl.text.trim()),
                requiresPrescription: _requiresPrescription,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
