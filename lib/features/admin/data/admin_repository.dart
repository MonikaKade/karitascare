import 'package:flutter/foundation.dart';

import '../../../core/auth/user_role.dart';
import '../../staff/domain/staff_models.dart';
import '../domain/admin_models.dart';

/// Repository contract so Backend (BE Eva) can swap [MockAdminRepository]
/// with Firestore & Cloud Functions without changing Admin UI screens.
abstract class AdminRepository {
  List<AdminOrder> loadOrders();
  List<AdminServicePackage> loadPackages();
  AdminSystemSettings loadSettings();
  List<AdminPromo> loadPromos();
  List<AdminStaffShift> loadShifts();
}

class MockAdminRepository implements AdminRepository {
  @override
  List<AdminOrder> loadOrders() => [
    AdminOrder(
      bookingId: 'adm-ord-1',
      bookingNumber: 'KHC-20261209-001',
      patientName: 'Ibu Maria Lende',
      noRmRs: 'RM-004192',
      categoryId: 'keperawatan',
      categoryName: 'Home Care Keperawatan',
      packageName: 'Perawatan Luka',
      simrsServiceCode: 'KHC-KEP-01',
      scheduledAt: DateTime(2026, 12, 9, 13, 30),
      status: AdminOrderStatus.pendingVerification,
      prescriptionLabel: 'Surat Pengantar Dokter (Perlu Verifikasi)',
      isPrescriptionVerified: false,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.pendingCheck,
      qrisProofLabel: 'bukti_qris_001.jpg',
      grandTotal: 175000,
    ),
    AdminOrder(
      bookingId: 'adm-ord-2',
      bookingNumber: 'KHC-20261209-003',
      patientName: 'Bapak Lukas Kaka',
      noRmRs: 'RM-002914',
      categoryId: 'fisioterapi',
      categoryName: 'Home Fisioterapi',
      packageName: 'Rehabilitasi Pasca Stroke',
      simrsServiceCode: 'KHC-FIS-01',
      scheduledAt: DateTime(2026, 12, 9, 15, 0),
      status: AdminOrderStatus.assigned,
      prescriptionLabel: 'Surat Rujukan Fisioterapi',
      isPrescriptionVerified: true,
      paymentMethod: PaymentMethod.cod,
      paymentStatus: PaymentStatus.unpaid,
      assignedStaffName: 'Ft. Melania Rara',
      grandTotal: 250000,
    ),
    AdminOrder(
      bookingId: 'adm-ord-3',
      bookingNumber: 'KHC-20261208-014',
      patientName: 'Bapak Yohanes Bora',
      noRmRs: 'RM-003810',
      categoryId: 'keperawatan',
      categoryName: 'Home Care Keperawatan',
      packageName: 'Pasang & Lepas Kateter',
      simrsServiceCode: 'KHC-KEP-02',
      scheduledAt: DateTime(2026, 12, 8, 10, 0),
      status: AdminOrderStatus.completed,
      prescriptionLabel: 'Resep Tindakan Invasif',
      isPrescriptionVerified: true,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
      assignedStaffName: 'Ns. Clara Ndapa',
      grandTotal: 220000,
      clinicalSummary: 'Kateter terpasang baik, TD 125/80 mmHg.',
      isExportedToSimrs: false,
    ),
    AdminOrder(
      bookingId: 'adm-ord-4',
      bookingNumber: 'KHC-20261208-020',
      patientName: 'Ibu Kristina Dairo',
      noRmRs: 'RM-005102',
      categoryId: 'lab',
      categoryName: 'Home Lab',
      packageName: 'Pengambilan Sampel Lab di Rumah',
      simrsServiceCode: 'KHC-LAB-01',
      scheduledAt: DateTime(2026, 12, 8, 8, 30),
      status: AdminOrderStatus.completed,
      prescriptionLabel: 'Formulir Permintaan Lab',
      isPrescriptionVerified: true,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
      assignedStaffName: 'An. Hendra Bali',
      grandTotal: 190000,
      clinicalSummary: 'Hasil darah lengkap terbit (PDF).',
      isExportedToSimrs: true,
    ),
  ];

  @override
  List<AdminServicePackage> loadPackages() => const [
    AdminServicePackage(
      packageId: 'pkg-kep-1',
      categoryId: 'keperawatan',
      categoryName: 'Home Care Keperawatan',
      simrsServiceCode: 'KHC-KEP-01',
      packageName: 'Perawatan Luka',
      description: 'Perawatan luka akut/kronis di rumah.',
      basePrice: 175000,
      requiresPrescription: false,
    ),
    AdminServicePackage(
      packageId: 'pkg-kep-2',
      categoryId: 'keperawatan',
      categoryName: 'Home Care Keperawatan',
      simrsServiceCode: 'KHC-KEP-02',
      packageName: 'Pasang & Lepas NGT / Kateter',
      description: 'Tindakan pemasangan atau pelepasan NGT/kateter.',
      basePrice: 220000,
      requiresPrescription: true,
    ),
    AdminServicePackage(
      packageId: 'pkg-fis-1',
      categoryId: 'fisioterapi',
      categoryName: 'Home Fisioterapi',
      simrsServiceCode: 'KHC-FIS-01',
      packageName: 'Rehabilitasi Pasca Stroke',
      description: 'Latihan fungsional & mobilitas pasca stroke.',
      basePrice: 250000,
      requiresPrescription: true,
    ),
    AdminServicePackage(
      packageId: 'pkg-lab-1',
      categoryId: 'lab',
      categoryName: 'Home Lab',
      simrsServiceCode: 'KHC-LAB-01',
      packageName: 'Pengambilan Sampel Lab di Rumah',
      description: 'Kunjungan analis lab untuk pengambilan sampel.',
      basePrice: 150000,
      requiresPrescription: true,
    ),
  ];

  @override
  AdminSystemSettings loadSettings() => const AdminSystemSettings(
    hospitalName: 'RS Karitas Weetabula',
    hospitalAddress: 'Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT',
    latitude: -9.4278,
    longitude: 119.2236,
    maxServiceRadiusKm: 15.0,
    pharmacyRatePerKm: 3000,
    emergencyPhone: '0821-9982-6890',
    infoPhone: '0821-3271-4351',
    hospitalQrisImageUrl: 'system_assets/qris_rs_karitas.png',
  );

  @override
  List<AdminPromo> loadPromos() => const [
    AdminPromo(
      promoId: 'promo-1',
      code: 'MARETSEHAT5',
      title: 'Promo Bulan Ini - Diskon 5%',
      discountType: 'percentage',
      discountValue: 5,
      minTransaction: 100000,
      quota: 50,
      usedCount: 12,
    ),
    AdminPromo(
      promoId: 'promo-2',
      code: 'ONGKIRHEMAT',
      title: 'Potongan Ongkir Farmasi Rp 10.000',
      discountType: 'fixed_amount',
      discountValue: 10000,
      minTransaction: 75000,
      quota: 30,
      usedCount: 8,
    ),
  ];

  @override
  List<AdminStaffShift> loadShifts() => const [
    AdminStaffShift(
      shiftId: 'sh-1',
      staffUid: 'staff-nurse-1',
      staffName: 'Ns. Clara Ndapa',
      staffRole: UserRole.nurse,
      dayOfWeek: 1,
      startTime: '08:00',
      endTime: '16:00',
    ),
    AdminStaffShift(
      shiftId: 'sh-2',
      staffUid: 'staff-physio-1',
      staffName: 'Ft. Melania Rara',
      staffRole: UserRole.physiotherapist,
      dayOfWeek: 2,
      startTime: '08:00',
      endTime: '16:00',
    ),
    AdminStaffShift(
      shiftId: 'sh-3',
      staffUid: 'staff-lab-1',
      staffName: 'An. Hendra Bali',
      staffRole: UserRole.labAnalyst,
      dayOfWeek: 3,
      startTime: '07:00',
      endTime: '15:00',
    ),
  ];
}

class AdminController extends ChangeNotifier {
  AdminController({AdminRepository? repository})
    : _repository = repository ?? MockAdminRepository() {
    _orders = _repository.loadOrders();
    _packages = _repository.loadPackages();
    _settings = _repository.loadSettings();
    _promos = _repository.loadPromos();
    _shifts = _repository.loadShifts();
  }

  final AdminRepository _repository;
  late final List<AdminOrder> _orders;
  late final List<AdminServicePackage> _packages;
  late AdminSystemSettings _settings;
  late final List<AdminPromo> _promos;
  late final List<AdminStaffShift> _shifts;

  List<AdminOrder> get orders => List.unmodifiable(_orders);
  List<AdminServicePackage> get packages => List.unmodifiable(_packages);
  AdminSystemSettings get settings => _settings;
  List<AdminPromo> get promos => List.unmodifiable(_promos);
  List<AdminStaffShift> get shifts => List.unmodifiable(_shifts);

  List<String> get availableStaffNames =>
      _shifts.map((s) => s.staffName).toSet().toList();

  int get pendingVerificationCount => _orders
      .where(
        (o) =>
            o.status == AdminOrderStatus.pendingVerification ||
            o.paymentStatus == PaymentStatus.pendingCheck,
      )
      .length;

  int get activeOrderCount => _orders
      .where(
        (o) =>
            o.status != AdminOrderStatus.completed &&
            o.status != AdminOrderStatus.cancelled,
      )
      .length;

  int get totalRevenuePaid => _orders
      .where((o) => o.paymentStatus == PaymentStatus.paid)
      .fold<int>(0, (sum, o) => sum + o.grandTotal);

  AdminOrder? findOrderById(String bookingId) {
    for (final o in _orders) {
      if (o.bookingId == bookingId) return o;
    }
    return null;
  }

  void verifyPrescription(String bookingId, {required bool approved}) {
    final idx = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (idx == -1) return;

    _orders[idx] = _orders[idx].copyWith(
      isPrescriptionVerified: approved,
      status: approved
          ? AdminOrderStatus.searchingStaff
          : AdminOrderStatus.cancelled,
    );
    // TODO(BE-Eva): Update `bookings/{bookingId}` (`is_prescription_verified`, `verified_by_uid`, `status`).
    notifyListeners();
  }

  void verifyQrisPayment(String bookingId) {
    final idx = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (idx == -1) return;

    _orders[idx] = _orders[idx].copyWith(paymentStatus: PaymentStatus.paid);
    // TODO(BE-Eva): Update `payments/{paymentId}.status = 'paid'` & `bookings/{bookingId}.payment_summary.status`.
    notifyListeners();
  }

  void assignStaffManually(String bookingId, String staffName) {
    final idx = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (idx == -1) return;

    _orders[idx] = _orders[idx].copyWith(
      assignedStaffName: staffName,
      status: AdminOrderStatus.assigned,
    );
    // TODO(BE-Eva): Manual override `assigned_staff_uid` & `assigned_staff_name` in Firestore.
    notifyListeners();
  }

  void savePackage(AdminServicePackage pkg) {
    final idx = _packages.indexWhere((p) => p.packageId == pkg.packageId);
    if (idx == -1) {
      _packages.add(pkg);
    } else {
      _packages[idx] = pkg;
    }
    // TODO(BE-Eva): Upsert `service_packages/{packageId}` in Firestore.
    notifyListeners();
  }

  void togglePackageActive(String packageId) {
    final idx = _packages.indexWhere((p) => p.packageId == packageId);
    if (idx == -1) return;
    _packages[idx] = _packages[idx].copyWith(
      isActive: !_packages[idx].isActive,
    );
    notifyListeners();
  }

  void updateSettings(AdminSystemSettings next) {
    _settings = next;
    // TODO(BE-Eva): Update `system_settings/global_config` in Firestore.
    notifyListeners();
  }

  void savePromo(AdminPromo promo) {
    final idx = _promos.indexWhere((p) => p.promoId == promo.promoId);
    if (idx == -1) {
      _promos.add(promo);
    } else {
      _promos[idx] = promo;
    }
    // TODO(BE-Eva): Upsert `promos/{promoId}` in Firestore.
    notifyListeners();
  }

  void togglePromoActive(String promoId) {
    final idx = _promos.indexWhere((p) => p.promoId == promoId);
    if (idx == -1) return;
    _promos[idx] = _promos[idx].copyWith(isActive: !_promos[idx].isActive);
    notifyListeners();
  }

  void addShift(AdminStaffShift shift) {
    _shifts.add(shift);
    // TODO(BE-Eva): Create `staff_shifts/{shiftId}` in Firestore.
    notifyListeners();
  }

  void toggleShiftActive(String shiftId) {
    final idx = _shifts.indexWhere((s) => s.shiftId == shiftId);
    if (idx == -1) return;
    _shifts[idx] = _shifts[idx].copyWith(isActive: !_shifts[idx].isActive);
    notifyListeners();
  }

  String generateCsvExport(List<AdminOrder> rows) {
    final buffer = StringBuffer(
      'booking_number,no_rm_rs,simrs_service_code,patient_name,category,package_name,grand_total,clinical_summary\n',
    );
    for (final row in rows) {
      final safeSummary = (row.clinicalSummary ?? '-').replaceAll(',', ';');
      buffer.writeln(
        '${row.bookingNumber},${row.noRmRs ?? "-"},${row.simrsServiceCode},${row.patientName},${row.categoryName},${row.packageName},${row.grandTotal},$safeSummary',
      );
    }
    return buffer.toString();
  }

  void markExportedToSimrs(List<String> bookingIds) {
    for (var i = 0; i < _orders.length; i++) {
      if (bookingIds.contains(_orders[i].bookingId)) {
        _orders[i] = _orders[i].copyWith(isExportedToSimrs: true);
      }
    }
    // TODO(BE-Eva): Batch update `is_exported_to_simrs = true` in Firestore.
    notifyListeners();
  }
}
