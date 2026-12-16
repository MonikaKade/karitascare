import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/design_system.dart';
import '../domain/patient_models.dart';

class AddressSaveButton extends StatefulWidget {
  const AddressSaveButton({
    super.key,
    required this.editing,
    required this.validate,
    required this.onSave,
  });

  final bool editing;
  final PatientAddress? Function() validate;
  final Future<void> Function(PatientAddress) onSave;

  @override
  State<AddressSaveButton> createState() => _AddressSaveButtonState();
}

class _AddressSaveButtonState extends State<AddressSaveButton> {
  bool saving = false;

  Future<void> save() async {
    if (saving) return;
    final address = widget.validate();
    if (address == null) return;
    setState(() => saving = true);
    try {
      await widget.onSave(address);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      feedback('Alamat gagal disimpan. Silakan coba lagi.', AppColors.error);
      return;
    }
    if (!mounted) return;
    feedback(
      widget.editing
          ? 'Alamat berhasil diperbarui!'
          : 'Alamat berhasil disimpan!',
      AppColors.success,
    );
    Navigator.of(context).pop();
  }

  void feedback(String message, Color color) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message, style: const TextStyle(color: Colors.white)),
          backgroundColor: color,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: PrimaryButton(
      label: 'Simpan alamat',
      isLoading: saving,
      onPressed: saving ? null : save,
    ),
  );
}
