import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/pharmacist_repository.dart';
import '../domain/pharmacy_models.dart';

/// Screen for Pharmacist to review prescriptions/OTC requests, input itemized
/// medication prices, confirm or reject, and dispatch to RS Courier.
class PharmacistOrderDetailScreen extends StatefulWidget {
  const PharmacistOrderDetailScreen({
    super.key,
    required this.bookingId,
    required this.controller,
  });

  final String bookingId;
  final PharmacistController controller;

  @override
  State<PharmacistOrderDetailScreen> createState() =>
      _PharmacistOrderDetailScreenState();
}

class _PharmacistOrderDetailScreenState
    extends State<PharmacistOrderDetailScreen> {
  late List<PharmacyItem> _draftItems;
  bool _initialized = false;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final order = widget.controller.findById(widget.bookingId);
        if (order == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Detail Pesanan Farmasi')),
            body: const Center(child: Text('Pesanan tidak ditemukan.')),
          );
        }

        if (!_initialized) {
          _draftItems = List<PharmacyItem>.from(order.items);
          _initialized = true;
        }

        final isEditable =
            order.status == PharmacyOrderStatus.pendingVerification ||
            order.status == PharmacyOrderStatus.patientRejectedChange;
        final itemsToDisplay = isEditable ? _draftItems : order.items;
        final subtotal = itemsToDisplay.fold<int>(
          0,
          (sum, item) => sum + item.subtotal,
        );
        final grandTotal = (subtotal + order.deliveryFee - order.discountAmount)
            .clamp(0, 1 << 30);

        return Scaffold(
          appBar: AppBar(title: Text(order.bookingNumber)),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              // Ringkasan Pasien & Status
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          StatusBadge(
                            label: order.status.label,
                            tone: order.status == PharmacyOrderStatus.cancelled ||
                                    order.status == PharmacyOrderStatus.patientRejectedChange
                                ? BadgeTone.error
                                : order.status == PharmacyOrderStatus.completed
                                ? BadgeTone.success
                                : BadgeTone.primary,
                          ),
                          StatusBadge(
                            label: order.patientType.label,
                            tone: BadgeTone.pending,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        order.patientName,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${order.patientPhone} • ${order.fullAddress} (${order.distanceFromRsKm} km)',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              if (order.status == PharmacyOrderStatus.pendingPatientApproval)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Perubahan item atau harga sedang menunggu persetujuan pasien. Jangan lanjutkan penagihan sebelum pasien menyetujui.',
                    ),
                  ),
                ),
              if (order.status == PharmacyOrderStatus.patientRejectedChange)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Pasien menolak usulan sebelumnya. Jika diperlukan, Farmasi dapat menyiapkan usulan baru; persetujuan pasien akan diminta kembali.',
                    ),
                  ),
                ),
              if (order.status == PharmacyOrderStatus.pendingPatientApproval)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Perubahan yang menunggu persetujuan pasien',
                        ),
                        Text(
                          'Total sebelumnya: Rp ${_formatRupiah(order.previousGrandTotal ?? 0)}',
                        ),
                        Text(
                          'Total usulan: Rp ${_formatRupiah(order.proposedGrandTotal ?? 0)}',
                        ),
                        for (final item in order.proposedItems)
                          Text(
                            '${item.itemName} • ${item.quantity} ${item.unit} × Rp ${_formatRupiah(item.unitPrice)}',
                          ),
                      ],
                    ),
                  ),
                ),

              // Viewer Resep / Daftar Permintaan OTC
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Resep / Permintaan Pasien',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      if (order.prescriptionLabel != null)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.accent),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.image_outlined,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(order.prescriptionLabel!)),
                            ],
                          ),
                        ),
                      if (order.otcRequestNotes != null) ...[
                        const SizedBox(height: 8),
                        Text(order.otcRequestNotes!),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Rincian Obat & Input Dinamis
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Rincian Item Obat',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (isEditable)
                            TextButton.icon(
                              onPressed: _showAddItemDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Tambah Obat'),
                            ),
                        ],
                      ),
                      if (itemsToDisplay.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Belum ada item obat. Tekan "Tambah Obat" untuk menginput rincian harga.',
                          ),
                        )
                      else
                        for (var i = 0; i < itemsToDisplay.length; i++)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(itemsToDisplay[i].itemName),
                            subtitle: Text(
                              '${itemsToDisplay[i].quantity} ${itemsToDisplay[i].unit} × Rp ${_formatRupiah(itemsToDisplay[i].unitPrice)}',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Rp ${_formatRupiah(itemsToDisplay[i].subtotal)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (isEditable)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppColors.error,
                                    ),
                                    onPressed: () =>
                                        setState(() => _draftItems.removeAt(i)),
                                  ),
                              ],
                            ),
                          ),
                      const Divider(),
                      _PriceRow(
                        label: 'Subtotal Obat',
                        value: 'Rp ${_formatRupiah(subtotal)}',
                      ),
                      _PriceRow(
                        label: 'Ongkos Kirim (${order.distanceFromRsKm} km)',
                        value: 'Rp ${_formatRupiah(order.deliveryFee)}',
                      ),
                      _PriceRow(
                        label: 'Total Tagihan',
                        value: 'Rp ${_formatRupiah(grandTotal)}',
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Aksi Petugas Farmasi
              if (isEditable) ...[
                ElevatedButton(
                  onPressed: _draftItems.isEmpty
                      ? null
                      : () async {
                          await widget.controller.verifyAndSendBill(
                            order.bookingId,
                            _draftItems,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Pemeriksaan tersimpan. Perubahan item atau harga akan menunggu persetujuan pasien.',
                              ),
                            ),
                          );
                        },
                  child: Text(
                    order.status == PharmacyOrderStatus.patientRejectedChange
                        ? 'Ajukan perubahan baru ke pasien'
                        : 'Konfirmasi Resep & Kirim Tagihan',
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => _showRejectDialog(order),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.error),
                  ),
                  child: const Text('Tolak Resep'),
                ),
              ] else if (order.status == PharmacyOrderStatus.readyToPack) ...[
                ElevatedButton.icon(
                  onPressed: () => widget.controller.markReadyAndFindCourier(
                    order.bookingId,
                  ),
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: const Text('Paket Siap — Cari Pengantar Obat RS'),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Future<void> _showAddItemDialog() async {
    final added = await showDialog<PharmacyItem>(
      context: context,
      builder: (context) => const _AddPharmacyItemDialog(),
    );

    if (added != null) {
      setState(() => _draftItems.add(added));
    }
  }

  Future<void> _showRejectDialog(PharmacyOrder order) async {
    final reasonCtrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tolak Resep'),
        content: TextField(
          controller: reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Alasan penolakan',
            hintText: 'Contoh: Resep tidak terbaca / stok kosong',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Tolak'),
          ),
        ],
      ),
    );

    final reason = reasonCtrl.text.trim().isEmpty
        ? 'Resep ditolak oleh Farmasi'
        : reasonCtrl.text.trim();
    reasonCtrl.dispose();

    if (confirmed == true) {
      widget.controller.rejectOrder(order.bookingId, reason);
    }
  }

  String _formatRupiah(int amount) {
    final raw = amount.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      final posFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (posFromEnd > 1 && posFromEnd % 3 == 1) {
        buffer.write('.');
      }
    }
    return buffer.toString();
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.value,
    this.isBold = false,
  });

  final String label;
  final String value;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.w700 : FontWeight.w400,
      fontSize: isBold ? 16 : 14,
      color: isBold ? AppColors.primary : AppColors.textPrimary,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(value, style: style),
        ],
      ),
    );
  }
}

class _AddPharmacyItemDialog extends StatefulWidget {
  const _AddPharmacyItemDialog();

  @override
  State<_AddPharmacyItemDialog> createState() => _AddPharmacyItemDialogState();
}

class _AddPharmacyItemDialogState extends State<_AddPharmacyItemDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _qtyCtrl = TextEditingController(text: '1');
  final _unitCtrl = TextEditingController(text: 'Strip');
  final _priceCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _unitCtrl.dispose();
    _priceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah Item Obat'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nama Obat/Alkes'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _qtyCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Jumlah'),
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                          ? 'Harus > 0'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _unitCtrl,
                      decoration: const InputDecoration(labelText: 'Satuan'),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Wajib diisi'
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Harga Satuan (Rp)',
                ),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                    ? 'Masukkan harga valid'
                    : null,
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
              PharmacyItem(
                itemId: 'item-${DateTime.now().millisecondsSinceEpoch}',
                itemName: _nameCtrl.text.trim(),
                quantity: int.parse(_qtyCtrl.text.trim()),
                unit: _unitCtrl.text.trim(),
                unitPrice: int.parse(_priceCtrl.text.trim()),
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
