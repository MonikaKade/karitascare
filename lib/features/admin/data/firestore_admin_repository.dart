import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/auth/user_role.dart';
import '../../staff/domain/staff_models.dart';
import '../domain/admin_models.dart';
import 'admin_repository.dart';

/// Firestore-backed implementation of [AdminRepository] for Karitas Home Care.
class FirestoreAdminRepository implements AdminRepository {
  FirestoreAdminRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String? get _currentUid => _auth.currentUser?.uid;

  @override
  List<AdminOrder> loadOrders() => const [];

  @override
  List<AdminServicePackage> loadPackages() => const [];

  @override
  AdminSystemSettings loadSettings() => const AdminSystemSettings(
        hospitalName: 'RS Karitas Weetabula',
        hospitalAddress:
            'Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT',
        latitude: -9.4281,
        longitude: 119.2403,
        maxServiceRadiusKm: 15.0,
        pharmacyRatePerKm: 3000,
        emergencyPhone: '0821-9982-6890',
        infoPhone: '0821-3271-4351',
        hospitalQrisImageUrl: '',
      );

  @override
  List<AdminPromo> loadPromos() => const [];

  @override
  List<AdminStaffShift> loadShifts() => const [];

  Stream<List<AdminOrder>> watchOrders() {
    return _db
        .collection('bookings')
        .orderBy('created_at', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(_orderFromDoc).toList());
  }

  Stream<List<AdminServicePackage>> watchPackages() {
    return _db
        .collection('service_packages')
        .snapshots()
        .map((snap) => snap.docs.map(_packageFromDoc).toList());
  }

  Stream<AdminSystemSettings> watchSettings() {
    return _db
        .collection('system_settings')
        .doc('global_config')
        .snapshots()
        .map((doc) {
          final data = doc.data();
          if (data == null) return loadSettings();
          final geo = data['hospital_coordinates'] as GeoPoint?;
          return AdminSystemSettings(
            hospitalName:
                (data['hospital_name'] as String?) ?? 'RS Karitas Weetabula',
            hospitalAddress: (data['hospital_address'] as String?) ?? '',
            latitude: geo?.latitude ?? -9.4281,
            longitude: geo?.longitude ?? 119.2403,
            maxServiceRadiusKm:
                ((data['max_service_radius_km'] as num?) ?? 15).toDouble(),
            pharmacyRatePerKm:
                ((data['pharmacy_rate_per_km'] as num?) ?? 3000).toInt(),
            emergencyPhone: (data['emergency_phone'] as String?) ?? '',
            infoPhone: (data['info_phone'] as String?) ?? '',
            hospitalQrisImageUrl:
                (data['hospital_qris_image_url'] as String?) ?? '',
          );
        });
  }

  Stream<List<AdminPromo>> watchPromos() {
    return _db
        .collection('promos')
        .snapshots()
        .map((snap) => snap.docs.map(_promoFromDoc).toList());
  }

  Stream<List<AdminStaffShift>> watchShifts() {
    return _db
        .collection('staff_shifts')
        .snapshots()
        .map((snap) => snap.docs.map(_shiftFromDoc).toList());
  }

  Future<void> verifyPrescription(
    String bookingId, {
    required bool approved,
  }) async {
    await _db.collection('bookings').doc(bookingId).update({
      'is_prescription_verified': approved,
      'verified_by_uid': _currentUid,
      'status': approved ? 'searching_staff' : 'cancelled',
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> verifyQrisPayment(String bookingId) async {
    final batch = _db.batch();
    final paymentSnap = await _db
        .collection('payments')
        .where('booking_id', isEqualTo: bookingId)
        .limit(1)
        .get();

    for (final doc in paymentSnap.docs) {
      batch.update(doc.reference, {
        'status': 'paid',
        'collected_by_uid': _currentUid,
        'paid_at': FieldValue.serverTimestamp(),
      });
    }

    batch.update(_db.collection('bookings').doc(bookingId), {
      'payment_summary.status': 'paid',
      'updated_at': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  Future<void> assignStaffManually({
    required String bookingId,
    required String staffUid,
    required String staffName,
  }) async {
    await _db.collection('bookings').doc(bookingId).update({
      'assigned_staff_uid': staffUid,
      'assigned_staff_name': staffName,
      'status': 'assigned',
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> upsertPackage(AdminServicePackage pkg) async {
    await _db.collection('service_packages').doc(pkg.packageId).set({
      'package_id': pkg.packageId,
      'category_id': pkg.categoryId,
      'category_name': pkg.categoryName,
      'simrs_service_code': pkg.simrsServiceCode,
      'name': pkg.packageName,
      'description': pkg.description,
      'base_price': pkg.basePrice,
      'requires_prescription': pkg.requiresPrescription,
      'is_active': pkg.isActive,
    }, SetOptions(merge: true));
  }

  Future<void> setPackageActive(String packageId, bool isActive) async {
    await _db
        .collection('service_packages')
        .doc(packageId)
        .update({'is_active': isActive});
  }

  Future<void> updateSettings(AdminSystemSettings next) async {
    await _db.collection('system_settings').doc('global_config').set({
      'hospital_name': next.hospitalName,
      'hospital_address': next.hospitalAddress,
      'hospital_coordinates': GeoPoint(next.latitude, next.longitude),
      'max_service_radius_km': next.maxServiceRadiusKm,
      'pharmacy_rate_per_km': next.pharmacyRatePerKm,
      'emergency_phone': next.emergencyPhone,
      'info_phone': next.infoPhone,
      'hospital_qris_image_url': next.hospitalQrisImageUrl,
    }, SetOptions(merge: true));
  }

  Future<void> upsertPromo(AdminPromo promo) async {
    await _db.collection('promos').doc(promo.promoId).set({
      'promo_id': promo.promoId,
      'code': promo.code,
      'title': promo.title,
      'discount_type': promo.discountType,
      'discount_value': promo.discountValue,
      'min_transaction': promo.minTransaction,
      'quota': promo.quota,
      'used_count': promo.usedCount,
      'is_active': promo.isActive,
    }, SetOptions(merge: true));
  }

  Future<void> setPromoActive(String promoId, bool isActive) async {
    await _db.collection('promos').doc(promoId).update({'is_active': isActive});
  }

  Future<void> createShift(AdminStaffShift shift) async {
    await _db.collection('staff_shifts').doc(shift.shiftId).set({
      'staff_uid': shift.staffUid,
      'staff_name': shift.staffName,
      'staff_role': shift.staffRole.firestoreValue,
      'day_of_week': shift.dayOfWeek,
      'start_time': shift.startTime,
      'end_time': shift.endTime,
      'is_active': shift.isActive,
    });
  }

  Future<void> setShiftActive(String shiftId, bool isActive) async {
    await _db
        .collection('staff_shifts')
        .doc(shiftId)
        .update({'is_active': isActive});
  }

  Future<void> markExportedToSimrs(List<String> bookingIds) async {
    if (bookingIds.isEmpty) return;
    final batch = _db.batch();
    for (final id in bookingIds) {
      batch.update(_db.collection('bookings').doc(id), {
        'is_exported_to_simrs': true,
        'updated_at': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  AdminOrder _orderFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    final patientSnapshot =
        (data['patient_snapshot'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final pricing =
        (data['pricing'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final paymentSummary =
        (data['payment_summary'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};

    final scheduledRaw = data['scheduled_at'];
    final scheduledAt = scheduledRaw is Timestamp
        ? scheduledRaw.toDate()
        : DateTime.now();

    return AdminOrder(
      bookingId: doc.id,
      bookingNumber: (data['booking_number'] as String?) ?? doc.id,
      patientName: (patientSnapshot['full_name'] as String?) ?? '-',
      noRmRs: patientSnapshot['no_rm_rs'] as String?,
      categoryId: (data['category_id'] as String?) ?? '',
      categoryName: (data['category_name'] as String?) ??
          (data['category_id'] as String?) ??
          '',
      packageName: (data['package_name'] as String?) ?? '',
      simrsServiceCode: (data['simrs_service_code'] as String?) ?? '-',
      scheduledAt: scheduledAt,
      status: _parseOrderStatus(data['status'] as String?),
      prescriptionLabel: data['prescription_url'] as String?,
      isPrescriptionVerified:
          (data['is_prescription_verified'] as bool?) ?? false,
      paymentMethod: _parsePaymentMethod(paymentSummary['method'] as String?),
      paymentStatus: _parsePaymentStatus(paymentSummary['status'] as String?),
      qrisProofLabel: data['qris_proof_url'] as String?,
      assignedStaffName: data['assigned_staff_name'] as String?,
      grandTotal: ((pricing['grand_total'] as num?) ?? 0).toInt(),
      clinicalSummary: data['clinical_summary'] as String?,
      isExportedToSimrs: (data['is_exported_to_simrs'] as bool?) ?? false,
    );
  }

  AdminServicePackage _packageFromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    return AdminServicePackage(
      packageId: doc.id,
      categoryId: (data['category_id'] as String?) ?? '',
      categoryName: (data['category_name'] as String?) ??
          (data['category_id'] as String?) ??
          '',
      simrsServiceCode: (data['simrs_service_code'] as String?) ?? '',
      packageName: (data['name'] as String?) ?? '',
      description: (data['description'] as String?) ?? '',
      basePrice: ((data['base_price'] as num?) ?? 0).toInt(),
      requiresPrescription: (data['requires_prescription'] as bool?) ?? false,
      isActive: (data['is_active'] as bool?) ?? true,
    );
  }

  AdminPromo _promoFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return AdminPromo(
      promoId: doc.id,
      code: (data['code'] as String?) ?? '',
      title: (data['title'] as String?) ?? '',
      discountType: (data['discount_type'] as String?) ?? 'percentage',
      discountValue: ((data['discount_value'] as num?) ?? 0).toInt(),
      minTransaction: ((data['min_transaction'] as num?) ?? 0).toInt(),
      quota: ((data['quota'] as num?) ?? 0).toInt(),
      usedCount: ((data['used_count'] as num?) ?? 0).toInt(),
      isActive: (data['is_active'] as bool?) ?? true,
    );
  }

  AdminStaffShift _shiftFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? const <String, dynamic>{};
    return AdminStaffShift(
      shiftId: doc.id,
      staffUid: (data['staff_uid'] as String?) ?? '',
      staffName: (data['staff_name'] as String?) ?? '',
      staffRole:
          UserRole.fromString(data['staff_role'] as String?) ?? UserRole.nurse,
      dayOfWeek: ((data['day_of_week'] as num?) ?? 1).toInt(),
      startTime: (data['start_time'] as String?) ?? '08:00',
      endTime: (data['end_time'] as String?) ?? '16:00',
      isActive: (data['is_active'] as bool?) ?? true,
    );
  }

  AdminOrderStatus _parseOrderStatus(String? value) {
    for (final status in AdminOrderStatus.values) {
      if (status.firestoreValue == value) return status;
    }
    return AdminOrderStatus.pendingVerification;
  }

  PaymentMethod _parsePaymentMethod(String? value) {
    for (final method in PaymentMethod.values) {
      if (method.firestoreValue == value) return method;
    }
    return PaymentMethod.cod;
  }

  PaymentStatus _parsePaymentStatus(String? value) {
    for (final status in PaymentStatus.values) {
      if (status.firestoreValue == value) return status;
    }
    return PaymentStatus.unpaid;
  }
}
