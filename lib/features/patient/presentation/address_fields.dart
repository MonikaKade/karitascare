import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/design_system.dart';

// https://github.com/cahyadsn/wilayah/blob/master/db/wilayah.sql
// Kepmendagri 300.2.2-2430 Tahun 2025. Indexed by parent code, then name.
Map<String, dynamic> _decode(String raw) =>
    jsonDecode(raw) as Map<String, dynamic>;

class AddressFields extends StatefulWidget {
  const AddressFields({super.key, this.initial, this.onLocationChanged});
  final VoidCallback? onLocationChanged;
  final String? initial;
  @override
  State<AddressFields> createState() => AddressFieldsState();
}

class AddressFieldsState extends State<AddressFields> {
  static const labels = [
    'Provinsi',
    'Kabupaten/Kota',
    'Kecamatan',
    'Desa/Kelurahan',
  ];
  final selected = List<String?>.filled(4, null);
  final street = TextEditingController();
  final number = TextEditingController();
  final postal = TextEditingController();
  final landmark = TextEditingController();
  Map<String, dynamic>? regions;
  bool failed = false;
  bool get ready => regions != null;
  String get district => selected[2]!;
  String get fullAddress => [
    street.text.trim(),
    'No. ${number.text.trim()}',
    'Desa/Kel. ${selected[3]}',
    'Kec. $district',
    selected[1]!,
    '${selected[0]} ${postal.text.trim()}',
    if (landmark.text.trim().isNotEmpty) 'Patokan: ${landmark.text.trim()}',
  ].join('\n');

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await rootBundle.loadStructuredData<Map<String, dynamic>>(
        'assets/regions/indonesia.json',
        (raw) => compute(_decode, raw),
      );
      if (!mounted) return;
      regions = data;
      restore(widget.initial ?? '');
      setState(() {});
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Map<String, dynamic> options(int level) {
    String parent = '';
    for (var i = 0; i < level; i++) {
      if (selected[i] == null) return const {};
      parent = regions![parent][selected[i]] as String;
    }
    return regions![parent] as Map<String, dynamic>;
  }

  // Keep legacy free-form text intact unless every region matches.
  void restore(String text) {
    street.text = text;
    final match = RegExp(
      r'^([\s\S]+)\nNo\. (.+)\nDesa/Kel\. (.+)\nKec\. (.+)\n(.+)\n(.+) (\d{5})(?:\nPatokan: (.+))?$',
    ).firstMatch(text);
    if (match == null) return;
    for (var i = 0; i < 4; i++) {
      final name = match[6 - i]!;
      if (!options(i).containsKey(name)) {
        selected.fillRange(0, 4, null);
        return;
      }
      selected[i] = name;
    }
    street.text = match[1]!;
    number.text = match[2]!;
    postal.text = match[7]!;
    landmark.text = match[8] ?? '';
  }

  @override
  void dispose() {
    for (final field in [street, number, postal, landmark]) {
      field.dispose();
    }
    super.dispose();
  }

  String? requiredValue(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi' : null;

  Widget dropdown(int level) {
    final names = options(level).keys;
    return DropdownButtonFormField<String>(
      key: ValueKey(selected.take(level).join('|')),
      initialValue: selected[level],
      decoration: InputDecoration(
        filled: true,
        fillColor: names.isEmpty ? AppColors.surface : AppColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        errorMaxLines: 3,
      ),
      style: AppTextStyles.bodyLarge,
      icon: const Icon(Icons.expand_more_rounded),
      iconEnabledColor: AppColors.primary,
      borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
      dropdownColor: AppColors.white,
      isDense: false,
      itemHeight: null,
      isExpanded: true,
      menuMaxHeight: 320,
      items: [
        for (final name in names)
          DropdownMenuItem(
            value: name,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Text(name),
            ),
          ),
      ],
      validator: requiredValue,
      onChanged: names.isEmpty
          ? null
          : (value) {
              if (selected[level] == value) return;
              setState(() {
                selected[level] = value;
                selected.fillRange(level + 1, 4, null);
              });
              widget.onLocationChanged?.call();
            },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return TextButton(
        onPressed: () {
          setState(() => failed = false);
          load();
        },
        child: const Text('Data wilayah gagal dimuat. Coba lagi'),
      );
    }
    if (!ready) return const LinearProgressIndicator();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 4; i++) ...[
          Text(
            labels[i],
            style: AppTextStyles.bodyMedium.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          dropdown(i),
          const SizedBox(height: AppSpacing.md),
        ],
        CustomTextField(
          controller: postal,
          onChanged: (_) => widget.onLocationChanged?.call(),
          label: 'Kode pos',
          prefixIcon: Icons.markunread_mailbox_outlined,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          validator: (value) => RegExp(r'^\d{5}$').hasMatch(value ?? '')
              ? null
              : 'Masukkan 5 digit kode pos',
        ),
        const SizedBox(height: 12),
        CustomTextField(
          controller: street,
          onChanged: (_) => widget.onLocationChanged?.call(),
          label: 'Nama jalan',
          prefixIcon: Icons.signpost_outlined,
          maxLines: 3,
          validator: requiredValue,
        ),
        const SizedBox(height: 12),
        CustomTextField(
          controller: number,
          onChanged: (_) => widget.onLocationChanged?.call(),
          label: 'Nomor rumah',
          prefixIcon: Icons.home_outlined,
          validator: requiredValue,
        ),
        const SizedBox(height: 12),
        CustomTextField(
          controller: landmark,
          label: 'Patokan (opsional)',
          prefixIcon: Icons.flag_outlined,
        ),
      ],
    );
  }
}
