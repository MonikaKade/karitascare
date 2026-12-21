import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/storage/supabase_storage_service.dart';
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
  bool _saving = false;
  bool _uploadingQris = false;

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
      body: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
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
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'QRIS resmi RS',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.hospitalQrisImageUrl.trim().isEmpty
                              ? 'QRIS belum dikonfigurasi. Pembayaran QRIS pasien belum tersedia.'
                              : 'Gambar QRIS resmi sudah dikonfigurasi.',
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _uploadingQris ? null : _pickAndUploadQris,
                          icon: _uploadingQris
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.qr_code_2),
                          label: Text(
                            _uploadingQris
                                ? 'Mengunggah QRIS…'
                                : s.hospitalQrisImageUrl.trim().isEmpty
                                ? 'Pilih gambar QRIS (PNG/JPG)'
                                : 'Ganti gambar QRIS',
                          ),
                        ),
                        const Text(
                          'Maksimal 10 MB. Gambar lama tetap digunakan jika penggantian gagal.',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Simpan Pengaturan Sistem'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadQris() async {
    if (_uploadingQris) return;
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image == null || !mounted) return;
      final extension = image.name.split('.').last.toLowerCase();
      final contentType = switch (extension) {
        'png' => 'image/png',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => null,
      };
      if (contentType == null) {
        throw const FormatException('Pilih gambar berformat PNG atau JPG.');
      }
      final bytes = await image.readAsBytes();
      if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
        throw const FormatException(
          'Ukuran gambar QRIS harus 10 MB atau kurang.',
        );
      }
      setState(() => _uploadingQris = true);
      await widget.controller.uploadHospitalQris(
        bytes: bytes,
        fileName: image.name,
        contentType: contentType,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('QRIS resmi berhasil diperbarui.')),
      );
    } on FormatException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on StorageApiException catch (error) {
      if (mounted) {
        final message = switch (error.statusCode) {
          401 => 'Sesi admin tidak tersedia atau kedaluwarsa. Masuk kembali.',
          403 =>
            'Akses upload QRIS ditolak. Pastikan akun memiliki akses admin.',
          413 => 'Ukuran gambar QRIS melebihi 10 MB.',
          415 => 'Format gambar tidak didukung. Gunakan PNG atau JPG.',
          _ => 'Upload QRIS gagal. Periksa koneksi lalu coba lagi.',
        };
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('QRIS gagal diperbarui. QRIS lama tetap digunakan.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _uploadingQris = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    final current = widget.controller.settings;
    setState(() => _saving = true);
    try {
      await widget.controller.updateSettings(
        current.copyWith(
          pharmacyRatePerKm: int.parse(_rateCtrl.text.trim()),
          maxServiceRadiusKm: double.parse(_radiusCtrl.text.trim()),
          emergencyPhone: _emergencyCtrl.text.trim(),
          infoPhone: _infoCtrl.text.trim(),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pengaturan sistem berhasil disimpan.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Pengaturan gagal disimpan. Periksa koneksi dan akses admin, lalu coba lagi.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
