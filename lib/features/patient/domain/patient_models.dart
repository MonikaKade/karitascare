import 'dart:math' as math;

class PatientPackage {
  const PatientPackage(this.id, this.category, this.name, this.description,
      this.document, this.price, {this.simrsCode = ''});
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
  PatientPackage('wound', 'keperawatan', 'Perawatan Luka', 'Kunjungan perawatan luka oleh perawat.', '', 100000),
  PatientPackage('ngt', 'keperawatan', 'Pasang/Lepas NGT & Kateter', 'Kunjungan pemasangan atau pelepasan alat sesuai instruksi klinis.', 'Resep / instruksi dokter', 120000),
  PatientPackage('injection', 'keperawatan', 'Injeksi IM/IV', 'Pemberian injeksi oleh petugas sesuai instruksi dokter.', 'Resep dokter', 80000),
  PatientPackage('infusion', 'keperawatan', 'Cairan Infus & Vitamin', 'Kunjungan pemberian cairan sesuai instruksi dokter.', 'Resep dokter', 150000),
  PatientPackage('mother', 'keperawatan', 'Pendampingan Ibu Pasca Melahirkan', 'Pendampingan dan pemantauan ibu.', '', 100000),
  PatientPackage('baby', 'keperawatan', 'Perawatan Bayi Baru Lahir', 'Pendampingan perawatan bayi oleh petugas.', '', 100000),
  PatientPackage('funeral', 'keperawatan', 'Perawatan Jenazah', 'Layanan perawatan jenazah oleh petugas.', '', 150000),
  PatientPackage('stroke', 'fisioterapi', 'Rehabilitasi Pasca Stroke', 'Kunjungan evaluasi dan rehabilitasi fisioterapi.', 'Surat rujukan/pengantar', 130000),
  PatientPackage('postop', 'fisioterapi', 'Fisioterapi Pasca Operasi', 'Kunjungan terapi pasca operasi.', 'Surat rujukan/pengantar', 130000),
  PatientPackage('joint', 'fisioterapi', 'Cedera Otot & Sendi', 'Kunjungan fisioterapi otot dan sendi.', 'Surat rujukan/pengantar', 130000),
  PatientPackage('elderly', 'fisioterapi', 'Fisioterapi Lansia', 'Kunjungan fisioterapi lansia.', 'Surat rujukan/pengantar', 130000),
  PatientPackage('child', 'fisioterapi', 'Fisioterapi Anak', 'Kunjungan fisioterapi anak.', 'Surat rujukan/pengantar', 130000),
  PatientPackage('otc', 'farmasi', 'Pembelian Obat & Alkes OTC', 'Permintaan obat bebas atau alat kesehatan untuk ditinjau farmasi.', '', null),
  PatientPackage('prb', 'farmasi', 'Pengiriman Obat Pasien PRB & Kronis', 'Pengiriman setelah peninjauan resep oleh farmasi.', 'Resep dokter', null),
  PatientPackage('general', 'farmasi', 'Pengiriman Obat Pasien Umum/Asuransi/Perusahaan', 'Pengiriman setelah peninjauan resep oleh farmasi.', 'Resep dokter', null),
  PatientPackage('lab', 'lab', 'Pengambilan Sampel di Rumah', 'Pengambilan sampel di lokasi pasien oleh petugas.', 'Formulir permintaan lab/pengantar dokter', 100000),
];

class PatientAddress {
  const PatientAddress(this.label, this.fullAddress, this.latitude, this.longitude);
  final String label, fullAddress;
  final double latitude, longitude;
}

double distanceKm(double lat1, double lon1, double lat2, double lon2) {
  const rad = math.pi / 180;
  final a = math.pow(math.sin((lat2-lat1)*rad/2), 2) +
      math.cos(lat1*rad)*math.cos(lat2*rad)*math.pow(math.sin((lon2-lon1)*rad/2), 2);
  return 6371 * 2 * math.asin(math.sqrt(a.clamp(0, 1)));
}
int shippingCost(double distance, int rate) => distance.ceil() * rate;
int demoDiscount(int subtotal, bool eligible) => eligible && subtotal >= 100000 ? (subtotal * 0.05).floor() : 0;
String rupiah(int? value) {
  if (value == null) return 'Menunggu harga farmasi';
  final s = value.toString();
  return 'Rp ${s.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.')}';
}
const bookingStages = ['pending_verification', 'waiting_payment', 'searching_staff', 'assigned', 'on_the_way', 'in_progress', 'completed'];
String bookingLabel(String status) => const {
  'pending_verification': 'Menunggu verifikasi', 'waiting_price': 'Menunggu harga farmasi',
  'waiting_payment': 'Menunggu pembayaran', 'searching_staff': 'Mencari petugas',
  'assigned': 'Petugas ditugaskan', 'on_the_way': 'Dalam perjalanan', 'in_progress': 'Tindakan berlangsung',
  'completed': 'Selesai', 'cancelled': 'Dibatalkan', 'canceled': 'Dibatalkan', 'rejected': 'Ditolak',
}[status] ?? status;
bool isFinished(String status) => ['completed','cancelled','canceled','rejected'].contains(status);

class DemoBooking {
  DemoBooking({required this.id, required this.package, required this.address,
    required this.scheduled, required this.notes, required this.documentName,
    required this.shipping, required this.voucher, required this.method,
    this.proofName, required this.status, this.servicePrice});
  final String id, notes, documentName;
  final PatientPackage package;
  final PatientAddress address;
  final DateTime scheduled;
  final int shipping;
  final bool voucher;
  String method, status;
  String? proofName;
  int? servicePrice;
  int get discount => demoDiscount(servicePrice ?? 0, voucher && !package.isPharmacy);
  int? get total => servicePrice == null ? null : servicePrice! + shipping - discount;
}
