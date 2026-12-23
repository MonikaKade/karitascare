import 'dart:math' as math;

class PatientPackage {
  const PatientPackage(
    this.id,
    this.category,
    this.name,
    this.description,
    this.document,
    this.price, {
    this.simrsCode = '',
  });
  final String id, category, name, description, document, simrsCode;
  final int? price;
  bool get needsDocument => document.isNotEmpty;
  bool get isPharmacy => category == 'farmasi';
  bool get isOtc => id == 'otc';
}

const patientCategories = <String, String>{
  'keperawatan': 'Home Care Keperawatan',
  'fisioterapi': 'Home Fisioterapi',
  'farmasi': 'Home Farmasi',
  'lab': 'Home Lab',
};

// Explicitly synthetic amounts and provisional document rules for UI testing.
const demoPackages = <PatientPackage>[
  PatientPackage(
    'wound',
    'keperawatan',
    'Perawatan Luka',
    'Kunjungan perawatan luka oleh perawat.',
    '',
    100000,
  ),
  PatientPackage(
    'ngt',
    'keperawatan',
    'Pasang/Lepas NGT & Kateter',
    'Kunjungan pemasangan atau pelepasan alat sesuai instruksi klinis.',
    'Resep / instruksi dokter',
    120000,
  ),
  PatientPackage(
    'injection',
    'keperawatan',
    'Injeksi IM/IV',
    'Pemberian injeksi oleh petugas sesuai instruksi dokter.',
    'Resep dokter',
    80000,
  ),
  PatientPackage(
    'infusion',
    'keperawatan',
    'Cairan Infus & Vitamin',
    'Kunjungan pemberian cairan sesuai instruksi dokter.',
    'Resep dokter',
    150000,
  ),
  PatientPackage(
    'mother',
    'keperawatan',
    'Pendampingan Ibu Pasca Melahirkan',
    'Pendampingan dan pemantauan ibu.',
    '',
    100000,
  ),
  PatientPackage(
    'baby',
    'keperawatan',
    'Perawatan Bayi Baru Lahir',
    'Pendampingan perawatan bayi oleh petugas.',
    '',
    100000,
  ),
  PatientPackage(
    'funeral',
    'keperawatan',
    'Perawatan Jenazah',
    'Layanan perawatan jenazah oleh petugas.',
    '',
    150000,
  ),
  PatientPackage(
    'stroke',
    'fisioterapi',
    'Rehabilitasi Pasca Stroke',
    'Kunjungan evaluasi dan rehabilitasi fisioterapi.',
    'Surat rujukan/pengantar',
    130000,
  ),
  PatientPackage(
    'postop',
    'fisioterapi',
    'Fisioterapi Pasca Operasi',
    'Kunjungan terapi pasca operasi.',
    'Surat rujukan/pengantar',
    130000,
  ),
  PatientPackage(
    'joint',
    'fisioterapi',
    'Cedera Otot & Sendi',
    'Kunjungan fisioterapi otot dan sendi.',
    'Surat rujukan/pengantar',
    130000,
  ),
  PatientPackage(
    'elderly',
    'fisioterapi',
    'Fisioterapi Lansia',
    'Kunjungan fisioterapi lansia.',
    'Surat rujukan/pengantar',
    130000,
  ),
  PatientPackage(
    'child',
    'fisioterapi',
    'Fisioterapi Anak',
    'Kunjungan fisioterapi anak.',
    'Surat rujukan/pengantar',
    130000,
  ),
  PatientPackage(
    'otc',
    'farmasi',
    'Pembelian Obat & Alkes OTC',
    'Permintaan obat bebas atau alat kesehatan untuk ditinjau farmasi.',
    '',
    null,
  ),
  PatientPackage(
    'prb',
    'farmasi',
    'Pengiriman Obat Pasien PRB & Kronis',
    'Pengiriman setelah peninjauan resep oleh farmasi.',
    'Resep dokter',
    null,
  ),
  PatientPackage(
    'general',
    'farmasi',
    'Pengiriman Obat Pasien Umum/Asuransi/Perusahaan',
    'Pengiriman setelah peninjauan resep oleh farmasi.',
    'Resep dokter',
    null,
  ),
  PatientPackage(
    'lab',
    'lab',
    'Pengambilan Sampel di Rumah',
    'Pengambilan sampel di lokasi pasien oleh petugas.',
    'Formulir permintaan lab/pengantar dokter',
    100000,
  ),
];

class HospitalPharmacyItem {
  const HospitalPharmacyItem({
    required this.id,
    required this.packageId, // 'otc' | 'prb' | 'general'
    required this.name,
    required this.unit,
    required this.price,
    this.categoryNote = '',
  });

  final String id;
  final String packageId;
  final String name;
  final String unit;
  final int price;
  final String categoryNote;
}

const demoPharmacyCatalog = <HospitalPharmacyItem>[
  // 1. Pembelian Obat & Alkes OTC
  HospitalPharmacyItem(
    id: 'otc-1',
    packageId: 'otc',
    name: 'Paracetamol 500 mg',
    unit: 'Strip (10 tablet)',
    price: 8000,
    categoryNote: 'Penurun demam & pereda nyeri',
  ),
  HospitalPharmacyItem(
    id: 'otc-2',
    packageId: 'otc',
    name: 'Vitamin C 500 mg',
    unit: 'Botol (30 tablet)',
    price: 35000,
    categoryNote: 'Suplemen daya tahan tubuh',
  ),
  HospitalPharmacyItem(
    id: 'otc-3',
    packageId: 'otc',
    name: 'Oralit Sachet',
    unit: 'Box (10 sachet)',
    price: 18000,
    categoryNote: 'Cairan rehidrasi diare',
  ),
  HospitalPharmacyItem(
    id: 'otc-4',
    packageId: 'otc',
    name: 'Antasida Doen Kunyah',
    unit: 'Strip (10 tablet)',
    price: 7000,
    categoryNote: 'Pereda maag & asam lambung',
  ),
  HospitalPharmacyItem(
    id: 'otc-5',
    packageId: 'otc',
    name: 'Plester Luka & Kasa Steril Set',
    unit: 'Pack',
    price: 25000,
    categoryNote: 'Alkes perawatan luka ringan',
  ),
  HospitalPharmacyItem(
    id: 'otc-6',
    packageId: 'otc',
    name: 'Termometer Digital',
    unit: 'Unit',
    price: 45000,
    categoryNote: 'Alat ukur suhu tubuh',
  ),
  HospitalPharmacyItem(
    id: 'otc-7',
    packageId: 'otc',
    name: 'Alkohol 70% 100 ml + Povidone Iodine 30 ml',
    unit: 'Paket',
    price: 28000,
    categoryNote: 'Antiseptik & P3K',
  ),

  // 2. Pengiriman Obat Pasien PRB & Kronis
  HospitalPharmacyItem(
    id: 'prb-1',
    packageId: 'prb',
    name: 'Amlodipine 5 mg',
    unit: 'Strip (10 tablet)',
    price: 12000,
    categoryNote: 'Obat rutin hipertensi',
  ),
  HospitalPharmacyItem(
    id: 'prb-2',
    packageId: 'prb',
    name: 'Metformin 500 mg',
    unit: 'Strip (10 tablet)',
    price: 15000,
    categoryNote: 'Obat rutin diabetes melitus',
  ),
  HospitalPharmacyItem(
    id: 'prb-3',
    packageId: 'prb',
    name: 'Glimepiride 2 mg',
    unit: 'Strip (10 tablet)',
    price: 22000,
    categoryNote: 'Obat rutin diabetes melitus',
  ),
  HospitalPharmacyItem(
    id: 'prb-4',
    packageId: 'prb',
    name: 'Simvastatin 10 mg',
    unit: 'Strip (10 tablet)',
    price: 16000,
    categoryNote: 'Penurun kolesterol',
  ),
  HospitalPharmacyItem(
    id: 'prb-5',
    packageId: 'prb',
    name: 'Captopril 25 mg',
    unit: 'Strip (10 tablet)',
    price: 10000,
    categoryNote: 'Obat rutin hipertensi',
  ),
  HospitalPharmacyItem(
    id: 'prb-6',
    packageId: 'prb',
    name: 'Salbutamol Inhaler 100 mcg',
    unit: 'Tube',
    price: 65000,
    categoryNote: 'Terapi asma / PPOK',
  ),

  // 3. Pengiriman Obat Pasien Umum / Asuransi / Perusahaan
  HospitalPharmacyItem(
    id: 'gen-1',
    packageId: 'general',
    name: 'Amoxicillin 500 mg',
    unit: 'Strip (10 kapsul)',
    price: 18000,
    categoryNote: 'Antibiotik (wajib resep dokter)',
  ),
  HospitalPharmacyItem(
    id: 'gen-2',
    packageId: 'general',
    name: 'Cefixime 100 mg',
    unit: 'Strip (10 kapsul)',
    price: 42000,
    categoryNote: 'Antibiotik (wajib resep dokter)',
  ),
  HospitalPharmacyItem(
    id: 'gen-3',
    packageId: 'general',
    name: 'Omeprazole 20 mg',
    unit: 'Strip (10 kapsul)',
    price: 24000,
    categoryNote: 'Terapi tukak lambung / GERD',
  ),
  HospitalPharmacyItem(
    id: 'gen-4',
    packageId: 'general',
    name: 'Ondansetron 4 mg',
    unit: 'Strip (10 tablet)',
    price: 28000,
    categoryNote: 'Pereda mual & muntah',
  ),
  HospitalPharmacyItem(
    id: 'gen-5',
    packageId: 'general',
    name: 'Ketorolac 10 mg',
    unit: 'Strip (10 tablet)',
    price: 25000,
    categoryNote: 'Analgesik pasca tindakan',
  ),
  HospitalPharmacyItem(
    id: 'gen-6',
    packageId: 'general',
    name: 'Cetirizine 10 mg',
    unit: 'Strip (10 tablet)',
    price: 12000,
    categoryNote: 'Antihistamin / alergi',
  ),
  HospitalPharmacyItem(
    id: 'gen-7',
    packageId: 'general',
    name: 'Azithromycin 500 mg',
    unit: 'Strip (6 tablet)',
    price: 48000,
    categoryNote: 'Antibiotik (wajib resep dokter)',
  ),
  HospitalPharmacyItem(
    id: 'gen-8',
    packageId: 'general',
    name: 'Ciprofloxacin 500 mg',
    unit: 'Strip (10 tablet)',
    price: 22000,
    categoryNote: 'Antibiotik (wajib resep dokter)',
  ),
  HospitalPharmacyItem(
    id: 'gen-9',
    packageId: 'general',
    name: 'Paracetamol 500 mg (Resep)',
    unit: 'Strip (10 tablet)',
    price: 8000,
    categoryNote: 'Penurun demam & pereda nyeri',
  ),
  HospitalPharmacyItem(
    id: 'gen-10',
    packageId: 'general',
    name: 'Ibuprofen 400 mg',
    unit: 'Strip (10 tablet)',
    price: 14000,
    categoryNote: 'Anti inflamasi & pereda nyeri',
  ),
  HospitalPharmacyItem(
    id: 'gen-11',
    packageId: 'general',
    name: 'Asam Mefenamat 500 mg',
    unit: 'Strip (10 kaplet)',
    price: 15000,
    categoryNote: 'Pereda nyeri (wajib resep dokter)',
  ),
  HospitalPharmacyItem(
    id: 'gen-12',
    packageId: 'general',
    name: 'Methylprednisolone 4 mg',
    unit: 'Strip (10 tablet)',
    price: 16000,
    categoryNote: 'Kortikosteroid / anti radang',
  ),
  HospitalPharmacyItem(
    id: 'gen-13',
    packageId: 'general',
    name: 'Ambroxol 30 mg',
    unit: 'Strip (10 tablet)',
    price: 11000,
    categoryNote: 'Pengencer dahak / batuk berdahak',
  ),
  HospitalPharmacyItem(
    id: 'gen-14',
    packageId: 'general',
    name: 'N-Acetylcysteine 200 mg',
    unit: 'Strip (10 kapsul)',
    price: 26000,
    categoryNote: 'Mukolitik / batuk berdahak',
  ),
  HospitalPharmacyItem(
    id: 'gen-15',
    packageId: 'general',
    name: 'Lansoprazole 30 mg',
    unit: 'Strip (10 kapsul)',
    price: 28000,
    categoryNote: 'Terapi asam lambung / maag',
  ),
  HospitalPharmacyItem(
    id: 'gen-16',
    packageId: 'general',
    name: 'Vitamin B Kompleks + B12',
    unit: 'Strip (10 tablet)',
    price: 32000,
    categoryNote: 'Suplemen saraf & pemulihan',
  ),
];

class PatientAddress {
  const PatientAddress(
    this.label,
    this.fullAddress,
    this.latitude,
    this.longitude, {
    this.id = '',
    this.district = 'Kota Tambolaka',
    this.distanceFromRsKm = 0,
    this.isPrimary = false,
  });

  final String id;
  final String label, fullAddress, district;
  final double latitude, longitude, distanceFromRsKm;
  final bool isPrimary;
}

class PatientCategory {
  const PatientCategory({
    required this.id,
    required this.name,
    required this.slug,
    required this.requiredStaffRole,
    this.iconUrl = '',
    this.isActive = true,
  });

  final String id;
  final String name;
  final String slug;
  final String requiredStaffRole;
  final String iconUrl;
  final bool isActive;
}

class PatientGlobalConfig {
  const PatientGlobalConfig({
    required this.hospitalName,
    required this.hospitalAddress,
    required this.hospitalLatitude,
    required this.hospitalLongitude,
    required this.maxServiceRadiusKm,
    required this.pharmacyRatePerKm,
    required this.emergencyPhone,
    required this.infoPhone,
    this.hospitalQrisImageUrl = '',
  });

  final String hospitalName;
  final String hospitalAddress;
  final double hospitalLatitude;
  final double hospitalLongitude;
  final double maxServiceRadiusKm;
  final int pharmacyRatePerKm;
  final String emergencyPhone;
  final String infoPhone;
  final String hospitalQrisImageUrl;
}

class PatientPromo {
  const PatientPromo({
    required this.id,
    required this.code,
    required this.title,
    required this.discountType,
    required this.discountValue,
    this.maxDiscountAmount,
    required this.minTransaction,
    required this.applicableCategories,
    required this.quota,
    required this.usedCount,
    required this.validFrom,
    required this.validUntil,
    required this.isActive,
  });

  final String id;
  final String code;
  final String title;
  final String discountType; // 'percentage' | 'fixed_amount'
  final int discountValue;
  final int? maxDiscountAmount;
  final int minTransaction;
  final List<String> applicableCategories;
  final int quota;
  final int usedCount;
  final DateTime validFrom;
  final DateTime validUntil;
  final bool isActive;

  bool isCurrentlyValid(DateTime now) =>
      isActive &&
      usedCount < quota &&
      !now.isBefore(validFrom) &&
      !now.isAfter(validUntil);

  bool isEligibleFor(int subtotal, String categoryId) {
    if (subtotal < minTransaction) return false;
    return applicableCategories.contains('all') ||
        applicableCategories.contains(categoryId);
  }

  int computeDiscount(int subtotal, String categoryId) {
    if (!isEligibleFor(subtotal, categoryId)) return 0;
    if (discountType == 'percentage') {
      final raw = (subtotal * discountValue / 100).floor();
      final capped = maxDiscountAmount != null
          ? math.min(raw, maxDiscountAmount!)
          : raw;
      return math.min(capped, subtotal);
    }
    return math.min(discountValue, subtotal);
  }
}

double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const rad = math.pi / 180;
  final a =
      math.pow(math.sin((lat2 - lat1) * rad / 2), 2) +
      math.cos(lat1 * rad) *
          math.cos(lat2 * rad) *
          math.pow(math.sin((lon2 - lon1) * rad / 2), 2);
  return 6371 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
}

bool isWithinServiceRadius(double distance, double maxRadiusKm) =>
    distance <= maxRadiusKm;
int shippingCost(double distance, int rate) => distance.ceil() * rate;
int demoDiscount(int subtotal, bool eligible) =>
    eligible && subtotal >= 100000 ? (subtotal * 0.05).floor() : 0;

String generateBookingNumber(DateTime now, {int? sequenceSuffix}) {
  final y = now.year.toString().padLeft(4, '0');
  final m = now.month.toString().padLeft(2, '0');
  final d = now.day.toString().padLeft(2, '0');
  final suffix = (sequenceSuffix ?? (now.millisecondsSinceEpoch % 900 + 100))
      .toString()
      .padLeft(3, '0');
  return 'KHC-$y$m$d-$suffix';
}

String resolvePharmacyPatientType(String packageId) {
  final lower = packageId.toLowerCase();
  if (lower.contains('otc')) return 'otc';
  if (lower.contains('prb')) return 'prb_kronis';
  return 'umum';
}

List<HospitalPharmacyItem> pharmacyItemsForPackage(PatientPackage package) {
  final key = '${package.id} ${package.name}'.toLowerCase();
  final groupId = key.contains('otc')
      ? 'otc'
      : (key.contains('prb') || key.contains('kronis'))
      ? 'prb'
      : 'general';
  return demoPharmacyCatalog.where((i) => i.packageId == groupId).toList();
}

String rupiah(int? value) {
  if (value == null) return 'Menunggu harga farmasi';
  final s = value.toString();
  return 'Rp ${s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
}

const bookingStages = [
  'pending_verification',
  'pending_patient_approval',
  'waiting_payment',
  'searching_staff',
  'assigned',
  'on_the_way',
  'in_progress',
  'completed',
  'patient_rejected_change',
];
String bookingLabel(String status) =>
    const {
      'pending_verification': 'Menunggu verifikasi',
      'waiting_price': 'Menunggu harga farmasi',
      'pending_patient_approval': 'Menunggu persetujuan perubahan',
      'patient_rejected_change': 'Perubahan ditolak pasien',
      'waiting_payment': 'Menunggu pembayaran',
      'ready_to_pack': 'Siap dikemas',
      'searching_staff': 'Mencari petugas',
      'assigned': 'Petugas ditugaskan',
      'on_the_way': 'Dalam perjalanan',
      'in_progress': 'Tindakan berlangsung',
      'completed': 'Selesai',
      'cancelled': 'Dibatalkan',
      'canceled': 'Dibatalkan',
      'rejected': 'Ditolak',
    }[status] ??
    status;
bool isFinished(String status) => [
  'completed',
  'cancelled',
  'canceled',
  'rejected',
  'patient_rejected_change',
].contains(status);

class DemoBooking {
  DemoBooking({
    required this.id,
    required this.package,
    required this.address,
    required this.scheduled,
    required this.notes,
    required this.documentName,
    required this.shipping,
    required this.voucher,
    required this.method,
    this.proofName,
    required this.status,
    this.servicePrice,
  });
  final String id, notes, documentName;
  final PatientPackage package;
  final PatientAddress address;
  final DateTime scheduled;
  final int shipping;
  final bool voucher;
  String method, status;
  String? proofName;
  int? servicePrice;
  int get discount =>
      demoDiscount(servicePrice ?? 0, voucher && !package.isPharmacy);
  int? get total =>
      servicePrice == null ? null : servicePrice! + shipping - discount;
}
