import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/patient_models.dart';

const pendingPharmacyPrice = 'Menunggu konfirmasi harga';

int? _safePriceNumber(Object? value) =>
    value is num && value.isFinite && value >= 0 && value == value.toInt()
    ? value.toInt()
    : null;

class PharmacyLine {
  const PharmacyLine(
    this.name,
    this.unit,
    this.quantity, {
    this.price,
    this.subtotal,
    this.itemId = '',
  });

  final String name, unit;
  final int quantity;
  final int? price, subtotal;
  final String itemId;

  factory PharmacyLine.fromSelection(HospitalPharmacyItem item, int quantity) {
    final price = item.price > 0 ? item.price : null;
    return PharmacyLine(
      item.name,
      item.unit,
      quantity,
      price: price,
      subtotal: price == null ? null : price * quantity,
      itemId: item.id,
    );
  }

  factory PharmacyLine.fromBooking(Map<String, dynamic> row) {
    final name = row['item_name'];
    final quantity = row['quantity'];
    if (name is! String ||
        name.trim().isEmpty ||
        quantity is! num ||
        !quantity.isFinite ||
        quantity <= 0 ||
        quantity != quantity.toInt()) {
      throw const FormatException('Rincian obat tidak lengkap');
    }
    int? amount(Object? value) {
      if (value == null) return null;
      if (value is! num ||
          !value.isFinite ||
          value < 0 ||
          value != value.toInt()) {
        throw const FormatException('Nominal obat tidak valid');
      }
      return value.toInt();
    }

    final price = amount(row['unit_price']);
    final subtotal = amount(row['subtotal']);
    final unit = row['unit'];
    return PharmacyLine(
      name,
      unit is String ? unit : '',
      quantity.toInt(),
      price: price,
      subtotal: subtotal ?? (price == null ? null : price * quantity.toInt()),
      itemId: row['item_id'] is String ? row['item_id'] as String : '',
    );
  }
}

class PharmacySelection {
  PharmacySelection(
    PatientPackage package,
    Map<String, int> quantities,
    String manual,
  ) : lines = List.unmodifiable([
        for (final item in pharmacyItemsForPackage(package))
          if ((quantities[item.id] ?? 0) > 0)
            PharmacyLine.fromSelection(item, quantities[item.id]!),
      ]),
      requiresReview = package.needsDocument || manual.trim().isNotEmpty;

  // The catalogue estimate is never used as the amount submitted for payment.
  PharmacySelection.request(
    Iterable<PharmacyLine> requested, {
    this.requiresReview = false,
  }) : lines = List.unmodifiable(requested);

  final List<PharmacyLine> lines;
  final bool requiresReview;

  int? get subtotal {
    if (lines.isEmpty ||
        lines.any(
          (line) =>
              line.price == null ||
              line.price! <= 0 ||
              line.subtotal == null ||
              line.subtotal! <= 0 ||
              line.subtotal != line.price! * line.quantity,
        )) {
      return null;
    }
    return lines.fold<int>(0, (sum, line) => sum + line.subtotal!);
  }

  int? get estimatedSubtotal => subtotal;
}

class VerifiedPharmacyBill extends StatelessWidget {
  const VerifiedPharmacyBill({
    super.key,
    required this.pricing,
    required this.items,
  });

  final Map pricing;
  final Stream<List<Map<String, dynamic>>> items;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: items,
        builder: (context, snapshot) {
          final rows = snapshot.data;
          var lines = <PharmacyLine>[];
          if (rows != null) {
            try {
              lines = rows.map(PharmacyLine.fromBooking).toList();
            } on FormatException {
              // The booking total is independent of item availability.
            }
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (snapshot.connectionState == ConnectionState.waiting)
                const LinearProgressIndicator()
              else if (snapshot.hasError || lines.isEmpty)
                const Text('Rincian obat belum tersedia.'),
              PharmacySummary.verified(pricing: pricing, lines: lines),
            ],
          );
        },
      );
}

class PharmacySummary extends StatelessWidget {
  PharmacySummary({
    super.key,
    required PharmacySelection selection,
    required int this.shipping,
    required int this.discount,
  }) : lines = selection.lines,
       subtotal = selection.subtotal,
       estimated = true,
       total = selection.estimatedSubtotal == null
           ? null
           : selection.estimatedSubtotal! + shipping - discount;

  PharmacySummary.verified({
    super.key,
    required Map pricing,
    this.lines = const [],
  }) : estimated = false,
       subtotal = _safePriceNumber(pricing['service_subtotal']),
       shipping = _safePriceNumber(pricing['delivery_fee']),
       discount = _safePriceNumber(pricing['discount_amount']),
       total = _safePriceNumber(pricing['grand_total']);

  final List<PharmacyLine> lines;
  final bool estimated;
  final int? subtotal, shipping, discount, total;

  Widget _amount(String label, String amount, {bool emphasized = false}) {
    final style = emphasized
        ? AppTextStyles.sectionTitle.copyWith(color: AppColors.primary)
        : AppTextStyles.titleMedium;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            label,
            style: emphasized
                ? AppTextStyles.titleMedium
                : AppTextStyles.bodyMedium,
          ),
          Text(amount, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.md),
      padding: AppSpacing.pagePadding,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        boxShadow: AppSpacing.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              Icon(Icons.receipt_long_outlined, color: AppColors.primary),
              SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Ringkasan pembayaran',
                  style: AppTextStyles.sectionTitle,
                ),
              ),
            ],
          ),
          for (final line in lines) ...[
            const SizedBox(height: AppSpacing.md),
            Text(line.name, style: AppTextStyles.titleMedium),
            if (line.price != null && line.subtotal != null)
              _amount(
                '${line.quantity} × ${rupiah(line.price)}${line.unit.isEmpty ? '' : ' / ${line.unit}'}',
                rupiah(line.subtotal),
              )
            else
              Text(
                '${line.quantity} ${line.unit}${estimated ? '' : ' · $pendingPharmacyPrice'}',
              ),
          ],
          const Divider(height: 24),
          if (subtotal != null) _amount('Subtotal obat', rupiah(subtotal)),
          if (shipping != null) _amount('Biaya pengiriman', rupiah(shipping)),
          if ((discount ?? 0) > 0) _amount('Diskon', '− ${rupiah(discount)}'),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
            ),
            child: total == null
                ? Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          pendingPharmacyPrice,
                          style: AppTextStyles.titleMedium.copyWith(
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ],
                  )
                : _amount(
                    estimated
                        ? 'Estimasi total pembayaran'
                        : 'Total pembayaran',
                    rupiah(total),
                    emphasized: true,
                  ),
          ),
          if (estimated) const SizedBox(height: AppSpacing.xs),
          if (estimated)
            Text(
              'Ini estimasi berdasarkan katalog. Jika perubahan item atau harga mengubah total, Farmasi akan meminta persetujuan Anda sebelum pembayaran.',
              style: AppTextStyles.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

// Demo only. A manual request or prescription has no confirmed catalogue price.
Future<int?> requestDemoSubtotal(BuildContext context) {
  final key = GlobalKey<FormState>();
  int? amount;
  return showDialog<int>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: const Text('Simulasi tagihan farmasi'),
      content: Form(
        key: key,
        child: TextFormField(
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Subtotal obat demo',
            prefixText: 'Rp ',
          ),
          validator: (value) {
            amount = int.tryParse(value ?? '');
            return (amount ?? 0) > 0 ? null : 'Masukkan nominal positif';
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('Batal'),
        ),
        TextButton(
          onPressed: () {
            if (key.currentState!.validate()) Navigator.pop(dialog, amount);
          },
          child: const Text('Konfirmasi tagihan'),
        ),
      ],
    ),
  );
}
