import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/theme/app_colors.dart';
import '../domain/staff_models.dart';

/// Bottom sheet / modal form for Nursing Note, Physiotherapy Evaluation, or Lab Result upload.
class MedicalRecordFormSheet extends StatefulWidget {
  const MedicalRecordFormSheet({
    super.key,
    required this.role,
    this.existingRecord,
    required this.onSave,
  });

  final UserRole role;
  final MedicalRecordEntry? existingRecord;
  final Future<void> Function(MedicalRecordEntry) onSave;

  @override
  State<MedicalRecordFormSheet> createState() => _MedicalRecordFormSheetState();
}

class _MedicalRecordFormSheetState extends State<MedicalRecordFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _bpController;
  late final TextEditingController _hrController;
  late final TextEditingController _tempController;
  late final TextEditingController _rrController;
  late final TextEditingController _spo2Controller;
  late final TextEditingController _notesController;
  late final List<String> _attachments;
  bool _saving = false;

  bool get _isLabAnalyst => widget.role == UserRole.labAnalyst;

  String get _formTitle => switch (widget.role) {
    UserRole.nurse => 'Catatan Asuhan Keperawatan',
    UserRole.physiotherapist => 'Evaluasi & Progres Fisioterapi',
    UserRole.labAnalyst => 'Unggah Hasil Pemeriksaan Lab',
    _ => 'Catatan Tindakan',
  };

  String get _recordType => switch (widget.role) {
    UserRole.nurse => 'nursing_note',
    UserRole.physiotherapist => 'physiotherapy_note',
    UserRole.labAnalyst => 'lab_result',
    _ => 'nursing_note',
  };

  @override
  void initState() {
    super.initState();
    final v = widget.existingRecord?.vitalSigns;
    _bpController = TextEditingController(text: v?.bloodPressure ?? '');
    _hrController = TextEditingController(text: v?.heartRate ?? '');
    _tempController = TextEditingController(text: v?.temperature ?? '');
    _rrController = TextEditingController(text: v?.respiratoryRate ?? '');
    _spo2Controller = TextEditingController(text: v?.spo2 ?? '');
    _notesController = TextEditingController(
      text: widget.existingRecord?.clinicalNotes ?? '',
    );
    _attachments = List<String>.from(
      widget.existingRecord?.attachmentNames ?? const [],
    );
  }

  @override
  void dispose() {
    _bpController.dispose();
    _hrController.dispose();
    _tempController.dispose();
    _rrController.dispose();
    _spo2Controller.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickAttachment() async {
    try {
      final result = await FilePicker.pickFiles(
        type: _isLabAnalyst ? FileType.custom : FileType.image,
        allowedExtensions: _isLabAnalyst ? const ['pdf', 'jpg', 'jpeg', 'png'] : null,
      );
      final path = result.singleOrNull?.path ?? result.singleOrNull?.name;
      if (path != null && mounted) {
        setState(() => _attachments.add(path));
      }
    } on MissingPluginException {
      _addMockAttachment();
    }
  }

  void _addMockAttachment() {
    final filename = _isLabAnalyst
        ? 'hasil_lab_${DateTime.now().millisecondsSinceEpoch}.pdf'
        : 'dokumentasi_${DateTime.now().millisecondsSinceEpoch}.jpg';
    setState(() => _attachments.add(filename));
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;
    if (_isLabAnalyst && _attachments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Harap lampirkan minimal 1 file hasil lab (PDF/JPG).'),
        ),
      );
      return;
    }

    final entry = MedicalRecordEntry(
      recordType: _recordType,
      clinicalNotes: _notesController.text.trim(),
      recordedAt: DateTime.now(),
      vitalSigns: _isLabAnalyst
          ? null
          : VitalSigns(
              bloodPressure: _bpController.text.trim(),
              heartRate: _hrController.text.trim(),
              temperature: _tempController.text.trim(),
              respiratoryRate: _rrController.text.trim(),
              spo2: _spo2Controller.text.trim(),
            ),
      attachmentNames: _attachments,
    );

    setState(() => _saving = true);
    try {
      await widget.onSave(entry);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        final message = error is StateError
            ? error.message
            : 'Rekam medis gagal disimpan. Periksa koneksi lalu coba lagi.';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_formTitle, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 16),

              if (!_isLabAnalyst) ...[
                Text(
                  'Tanda-Tanda Vital',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _VitalInput(
                        controller: _bpController,
                        label: 'Tekanan Darah',
                        hint: '120/80',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _VitalInput(
                        controller: _hrController,
                        label: 'Nadi (x/mnt)',
                        hint: '80',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _VitalInput(
                        controller: _tempController,
                        label: 'Suhu (°C)',
                        hint: '36.5',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _VitalInput(
                        controller: _rrController,
                        label: 'Napas (x/mnt)',
                        hint: '18',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _VitalInput(
                        controller: _spo2Controller,
                        label: 'SpO2 (%)',
                        hint: '98',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],

              TextFormField(
                controller: _notesController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: _isLabAnalyst
                      ? 'Keterangan Hasil Laboratorium'
                      : 'Catatan Tindakan / Evaluasi Terapi',
                  hintText: _isLabAnalyst
                      ? 'Contoh: Hasil darah lengkap & glukosa puasa terlampir.'
                      : 'Tuliskan tindakan medis, respons pasien, dan saran tindak lanjut...',
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Catatan wajib diisi'
                    : null,
              ),
              const SizedBox(height: 16),

              OutlinedButton.icon(
                onPressed: _pickAttachment,
                icon: Icon(
                  _isLabAnalyst
                      ? Icons.upload_file_rounded
                      : Icons.add_a_photo_outlined,
                ),
                label: Text(
                  _isLabAnalyst
                      ? 'Pilih File Hasil Lab (PDF / JPG)'
                      : 'Lampirkan Foto Dokumentasi Tindakan',
                ),
              ),
              if (_attachments.isNotEmpty) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _attachments
                      .map(
                        (file) => Chip(
                          backgroundColor: AppColors.accent,
                          label: Text(
                            file,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 12,
                            ),
                          ),
                          onDeleted: () =>
                              setState(() => _attachments.remove(file)),
                        ),
                      )
                      .toList(),
                ),
              ],
              const SizedBox(height: 20),

              ElevatedButton(
                onPressed: _saving ? null : _submit,
                child: Text(
                  _saving ? 'Mengunggah lampiran...' : 'Simpan Rekam Tindakan',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VitalInput extends StatelessWidget {
  const _VitalInput({
    required this.controller,
    required this.label,
    required this.hint,
  });

  final TextEditingController controller;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: AppColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
