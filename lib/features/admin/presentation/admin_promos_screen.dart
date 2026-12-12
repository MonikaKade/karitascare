import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/status_badge.dart';
import '../data/admin_repository.dart';
import '../domain/admin_models.dart';

/// Manage discount promos & vouchers (`promos`).
class AdminPromosScreen extends StatelessWidget {
  const AdminPromosScreen({super.key, required this.controller});

  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final promos = controller.promos;
        return Scaffold(
          appBar: AppBar(title: const Text('Kelola Promo & Voucher')),
          floatingActionButton: FloatingActionButton.extended(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.white,
            onPressed: () => _showAddPromoDialog(context),
            icon: const Icon(Icons.add),
            label: const Text('Buat Promo'),
          ),
          body: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            itemCount: promos.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final promo = promos[index];
              final discountText = promo.discountType == 'percentage'
                  ? 'Diskon ${promo.discountValue}%'
                  : 'Potongan Rp ${promo.discountValue}';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          StatusBadge(
                            label: promo.code,
                            tone: BadgeTone.pending,
                          ),
                          Switch(
                            value: promo.isActive,
                            activeThumbColor: AppColors.primary,
                            onChanged: (_) =>
                                controller.togglePromoActive(promo.promoId),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        promo.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$discountText • Min. transaksi Rp ${promo.minTransaction}',
                      ),
                      Text(
                        'Kuota terpakai: ${promo.usedCount} / ${promo.quota}',
                        style: Theme.of(context).textTheme.bodySmall,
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

  Future<void> _showAddPromoDialog(BuildContext context) async {
    final promo = await showDialog<AdminPromo>(
      context: context,
      builder: (context) => const _AddPromoDialog(),
    );
    if (promo != null) {
      controller.savePromo(promo);
    }
  }
}

class _AddPromoDialog extends StatefulWidget {
  const _AddPromoDialog();

  @override
  State<_AddPromoDialog> createState() => _AddPromoDialogState();
}

class _AddPromoDialogState extends State<_AddPromoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _minTransactionCtrl =
      TextEditingController(text: '50000');
  final _quotaCtrl = TextEditingController(text: '25');
  String _discountType = 'percentage';
  DateTime _validFrom = DateTime.now();
  DateTime _validUntil =
      DateTime.now().add(const Duration(days: 30));
  final Set<String> _applicableCategories =
      <String>{'all'};

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _valueCtrl.dispose();
    _minTransactionCtrl.dispose();
    _quotaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buat Voucher Promo'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(labelText: 'Kode Promo'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(labelText: 'Judul Promo'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _valueCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: _discountType == 'percentage'
                      ? 'Diskon (%)'
                      : 'Nilai diskon nominal',
                ),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                    ? 'Masukkan angka > 0'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _quotaCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Kuota'),
                validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                    ? 'Masukkan kuota > 0'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _minTransactionCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Minimum transaksi'),
                validator: (v) =>
                    (int.tryParse(v ?? '') ?? -1) < 0
                        ? 'Masukkan nominal minimum'
                        : null,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _discountType,
                decoration: const InputDecoration(labelText: 'Jenis diskon'),
                items: const [
                  DropdownMenuItem(
                    value: 'percentage',
                    child: Text('Persentase'),
                  ),
                  DropdownMenuItem(
                    value: 'fixed_amount',
                    child: Text('Nominal tetap'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _discountType = value);
                  }
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Valid dari'),
                subtitle: Text(_validFrom.toLocal().toString().split(' ')[0]),
                trailing: const Icon(Icons.calendar_month_outlined),
                onTap: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: _validFrom,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (selected != null) {
                    setState(() => _validFrom = selected);
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Berlaku sampai'),
                subtitle: Text(_validUntil.toLocal().toString().split(' ')[0]),
                trailing: const Icon(Icons.calendar_month_outlined),
                onTap: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: _validUntil,
                    firstDate: _validFrom,
                    lastDate: DateTime(2100),
                  );
                  if (selected != null) {
                    setState(() => _validUntil = selected);
                  }
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final category in const [
                    'all',
                    'keperawatan',
                    'fisioterapi',
                    'farmasi',
                    'lab',
                  ])
                    FilterChip(
                      label: Text(category),
                      selected: _applicableCategories.contains(category),
                      onSelected: (selected) {
                        setState(() {
                          if (category == 'all') {
                            _applicableCategories
                              ..clear()
                              ..add('all');
                          } else {
                            _applicableCategories.remove('all');
                            if (selected) {
                              _applicableCategories.add(category);
                            } else {
                              _applicableCategories.remove(category);
                            }
                            if (_applicableCategories.isEmpty) {
                              _applicableCategories.add('all');
                            }
                          }
                        });
                      },
                    ),
                ],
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
              AdminPromo(
                promoId: 'promo-${DateTime.now().millisecondsSinceEpoch}',
                code: _codeCtrl.text.trim().toUpperCase(),
                title: _titleCtrl.text.trim(),
                discountType: _discountType,
                discountValue: int.parse(_valueCtrl.text.trim()),
                minTransaction: int.parse(_minTransactionCtrl.text.trim()),
                quota: int.parse(_quotaCtrl.text.trim()),
                usedCount: 0,
                applicableCategories:
                    _applicableCategories.toList(),
                validFrom: _validFrom,
                validUntil: _validUntil,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
