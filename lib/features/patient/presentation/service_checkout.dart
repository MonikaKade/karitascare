import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../domain/patient_models.dart';
import 'address_location.dart';
import 'pharmacy_summary.dart';

const _wine = AppColors.primary;
const _gap = SizedBox(height: 12);
const _title = AppTextStyles.titleMedium;

class ServiceCheckout extends StatelessWidget {
  const ServiceCheckout({
    super.key,
    this.summary,
    required this.package,
    required this.scheduled,
    required this.shipping,
    required this.discount,
    required this.serviceTotal,
    required this.method,
    required this.onMethod,
    this.promos = const [],
    this.proof,
    this.retry = false,
    this.retryLabel = 'Kirim ulang bukti QRIS',
    this.qrisAvailable = true,

    required this.address,
    required this.hospital,
    required this.document,
    required this.notes,
    required this.demo,
    required this.busy,
    required this.onSubmit,
  });
  final PharmacySummary? summary;
  final PatientPackage package;
  final DateTime scheduled;
  final int shipping, discount;
  final int? serviceTotal;
  final String method;
  final ValueChanged<String>? onMethod;
  final List<Widget> promos;
  final Widget? proof;
  final bool retry;
  final String retryLabel;
  final bool qrisAvailable;
  int? get amount => package.isPharmacy ? summary?.total : serviceTotal;
  String get totalLabel => package.isPharmacy && amount != null
      ? 'Estimasi total'
      : 'Total pembayaran';
  final String notes;
  final String? document;
  final PatientAddress address;
  final LatLng hospital;
  final bool demo, busy;
  final VoidCallback onSubmit;

  Widget _panel(List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppSpacing.softShadow,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _icon(IconData icon) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: _wine),
  );

  Widget _heading(IconData icon, String title) => Row(
    children: [
      _icon(icon),
      const SizedBox(width: 12),
      Expanded(child: Text(title, style: AppTextStyles.sectionTitle)),
    ],
  );

  Widget _pair(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: 10,
      children: [
        Text(label),
        Text(value, style: _title),
      ],
    ),
  );

  Widget _product(PharmacyLine line) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _icon(Icons.medication_outlined),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(line.name, style: _title),
            Text(
              line.price == null
                  ? 'Harga belum tersedia'
                  : '${rupiah(line.price)}${line.unit.isEmpty ? "" : " / ${line.unit}"}',
              style: AppTextStyles.bodyMedium,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '× ${line.quantity}${line.price == null ? " ${line.unit}" : ""}',
                    semanticsLabel: 'Jumlah ${line.quantity} ${line.unit}',
                    style: _title.copyWith(color: _wine),
                  ),
                ),
                if (line.subtotal != null)
                  Text(
                    rupiah(line.subtotal),
                    semanticsLabel: 'Subtotal ${rupiah(line.subtotal)}',
                    style: _title,
                  ),
              ],
            ),
          ],
        ),
      ),
    ],
  );

  Widget _steps(BuildContext context) {
    const labels = ['Pesan', 'Cek harga', 'Bayar'];
    const icons = [
      Icons.shopping_bag_outlined,
      Icons.fact_check_outlined,
      Icons.wallet_outlined,
    ];
    return Column(
      children: [
        Row(
          children: [
            for (int i = 0; i < 3; i++)
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: Divider(
                        color: i == 0 ? Colors.transparent : AppColors.accent,
                        thickness: 2,
                      ),
                    ),
                    CircleAvatar(
                      radius: 21,
                      backgroundColor: i == 0 ? _wine : AppColors.surface,
                      child: Icon(
                        icons[i],
                        color: i == 0 ? Colors.white : AppColors.textSecondary,
                      ),
                    ),
                    Expanded(
                      child: Divider(
                        color: i == 2 ? Colors.transparent : AppColors.accent,
                        thickness: 2,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < 3; i++)
              Expanded(
                child: Semantics(
                  selected: i == 0,
                  child: Text(
                    labels[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: i == 0 ? FontWeight.bold : FontWeight.normal,
                      color: i == 0 ? _wine : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _footer(BuildContext context) {
    final price = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(totalLabel, style: AppTextStyles.bodyMedium),
        Text(
          amount == null ? pendingPharmacyPrice : rupiah(amount),
          style: _title.copyWith(
            fontSize: amount == null ? 16 : 23,
            color: _wine,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
    final button = FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: _wine,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 54),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: busy ? null : onSubmit,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              busy
                  ? (demo ? 'Permintaan terkirim' : 'Memproses…')
                  : retry
                  ? retryLabel
                  : 'Buat Pesanan',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          if (busy && demo)
            const Icon(Icons.check)
          else if (busy)
            const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            const Icon(Icons.arrow_forward_rounded),
        ],
      ),
    );
    return Material(
      color: Colors.white,
      elevation: 12,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 720),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: LayoutBuilder(
              builder: (context, c) =>
                  c.maxWidth < 480 * MediaQuery.textScalerOf(context).scale(1)
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [price, _gap, button],
                    )
                  : Row(
                      children: [
                        Expanded(child: price),
                        const SizedBox(width: 16),
                        Expanded(child: button),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  String get scheduleLabel {
    final t = scheduled.toUtc().add(const Duration(hours: 8));
    const months = [
      'Januari',
      'Februari',
      'Maret',
      'April',
      'Mei',
      'Juni',
      'Juli',
      'Agustus',
      'September',
      'Oktober',
      'November',
      'Desember',
    ];
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.day} ${months[t.month - 1]} ${t.year} • ${two(t.hour)}.${two(t.minute)} WITA';
  }

  @override
  Widget build(BuildContext context) {
    final pharmacy = package.isPharmacy;
    final point = LatLng(address.latitude, address.longitude);
    final located = AddressLocation.valid(point) && point != hospital;
    final icon = switch (package.category) {
      'farmasi' => Icons.local_pharmacy_outlined,
      'keperawatan' => Icons.medical_services_outlined,
      'fisioterapi' => Icons.accessibility_new,
      'lab' => Icons.science_outlined,
      _ => Icons.assignment_outlined,
    };
    final lines = summary?.lines ?? const <PharmacyLine>[];
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: _wine,
        foregroundColor: Colors.white,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Ringkasan Checkout',
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      bottomNavigationBar: _footer(context),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: _wine,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.assignment_turned_in_outlined,
                        color: AppColors.surface,
                        size: 42,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Konfirmasi Pesanan',
                              style: AppTextStyles.sectionTitle.copyWith(
                                color: Colors.white,
                                fontSize: 21,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              demo
                                  ? 'Periksa pesanan simulasi. Tidak ada transaksi ke RS.'
                                  : 'Periksa kembali layanan, alamat, dan cara bayar Anda.',
                              style: AppTextStyles.bodyMedium.copyWith(
                                color: AppColors.surface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (pharmacy) _panel([_steps(context)]),
                _panel([
                  _heading(
                    icon,
                    patientCategories[package.category] ?? package.category,
                  ),
                  _gap,
                  Text(
                    package.name,
                    style: _title.copyWith(fontSize: 18, color: _wine),
                  ),
                  if (pharmacy) ...[
                    const Divider(height: 28),
                    for (final (i, line) in lines.indexed) ...[
                      if (i > 0) const Divider(height: 32),
                      _product(line),
                    ],
                    if (lines.isEmpty)
                      const Text(
                        'Farmasi akan memeriksa rincian permintaan Anda.',
                      ),
                  ] else ...[
                    _pair('Harga layanan', rupiah(package.price)),
                    const Divider(height: 24),
                    Row(
                      children: [
                        const Icon(Icons.calendar_month_outlined, color: _wine),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Jadwal kunjungan'),
                              Text(scheduleLabel, style: _title),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (notes.trim().isNotEmpty) ...[
                    _gap,
                    const Text('Catatan', style: _title),
                    Text(notes),
                  ],
                  if (document?.isNotEmpty == true) ...[
                    _gap,
                    const Text('Dokumen', style: _title),
                    Text(document!),
                  ],
                ]),
                _panel([
                  _heading(
                    Icons.location_on_outlined,
                    pharmacy ? 'Alamat Pengiriman' : 'Lokasi Kunjungan',
                  ),
                  _gap,
                  if (address.label.trim().isNotEmpty)
                    Text(address.label, style: _title),
                  Text(
                    address.fullAddress,
                    style: const TextStyle(fontSize: 16, height: 1.45),
                  ),
                  if (located) ...[
                    _gap,
                    const Row(
                      children: [
                        Icon(Icons.pin_drop_outlined, size: 20, color: _wine),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Titik lokasi tersimpan',
                            style: TextStyle(
                              color: _wine,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ]),
                if (promos.isNotEmpty)
                  _panel([
                    _heading(Icons.local_offer_outlined, 'Promo'),
                    _gap,
                    ...promos,
                  ]),
                _panel([
                  _heading(
                    Icons.account_balance_wallet_outlined,
                    'Metode Pembayaran',
                  ),
                  _gap,
                  if (pharmacy) ...[
                    const Text(
                      'Pilihan Anda berlaku selama sesi ini. Konfirmasikan kembali saat tagihan farmasi tersedia di Pesanan.',
                    ),
                    _gap,
                  ],
                  CheckoutPaymentCards(
                    method: method,
                    onChanged: busy ? null : onMethod,
                    qrisAvailable: qrisAvailable,
                  ),
                  if (proof != null) ...[_gap, proof!],
                ]),
                _panel([
                  ExpansionTile(
                    initiallyExpanded: true,
                    tilePadding: EdgeInsets.zero,
                    shape: const Border(),
                    collapsedShape: const Border(),
                    title: _heading(
                      Icons.receipt_long_outlined,
                      'Rincian Pembayaran',
                    ),
                    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (pharmacy)
                        _pair(
                          'Subtotal obat',
                          summary?.subtotal == null
                              ? 'Belum tersedia'
                              : rupiah(summary?.subtotal),
                        )
                      else
                        _pair('Harga layanan', rupiah(package.price)),
                      _pair('Ongkir', rupiah(shipping)),
                      _pair(
                        'Potongan promo',
                        discount > 0
                            ? '− ${rupiah(discount)}'
                            : rupiah(discount),
                      ),
                      const Divider(height: 24),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 8,
                        children: [
                          Text(totalLabel, style: _title),
                          Text(
                            amount == null ? 'Belum tersedia' : rupiah(amount),
                            style: _title.copyWith(color: _wine, fontSize: 21),
                          ),
                        ],
                      ),
                      if (pharmacy) ...[
                        _gap,
                        const Text(
                          'Tagihan final tersedia di menu Pesanan setelah harga dikonfirmasi oleh farmasi.',
                          style: AppTextStyles.bodyMedium,
                        ),
                      ],
                    ],
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CheckoutPaymentCards extends StatelessWidget {
  const CheckoutPaymentCards({
    super.key,
    required this.method,
    required this.onChanged,
    this.qrisAvailable = true,
  });
  final String method;
  final ValueChanged<String>? onChanged;
  final bool qrisAvailable;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      _card(
        'cod',
        Icons.payments_outlined,
        'Tunai di Tempat (COD)',
        'Bayar tunai saat petugas atau kurir tiba.',
      ),
      _gap,
      _card(
        'qris',
        Icons.qr_code_2,
        'QRIS RS Karitas Weetabula',
        qrisAvailable
            ? 'Bayar secara digital melalui aplikasi bank atau dompet digital.'
            : 'QRIS belum tersedia',
        enabled: qrisAvailable,
      ),
    ],
  );
  Widget _card(
    String value,
    IconData icon,
    String title,
    String detail, {
    bool enabled = true,
  }) {
    final selected = method == value;
    final radius = BorderRadius.circular(16);
    return Semantics(
      selected: selected,
      button: true,
      inMutuallyExclusiveGroup: true,
      child: AnimatedContainer(
        key: ValueKey('payment-$value'),
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFF1F3) : Colors.white,
          borderRadius: radius,
          border: Border.all(
            color: selected ? _wine : const Color(0xFFDDD6D5),
            width: 2,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: radius,
            onTap: onChanged == null || !enabled
                ? null
                : () => onChanged!(value),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(icon, color: _wine, size: 28),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: _title.copyWith(
                            color: selected ? _wine : AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(detail, style: AppTextStyles.bodyMedium),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? _wine : Colors.white,
                      border: Border.all(
                        color: selected ? _wine : AppColors.textSecondary,
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 20,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
