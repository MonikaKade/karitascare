import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
    FirebaseFunctions? functions,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _functions =
           functions ??
           FirebaseFunctions.instanceFor(region: 'asia-southeast2');

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  String? get _currentUid => _auth.currentUser?.uid;

  @override
  List<AdminOrder> loadOrders() => const [];

  @override
  List<AdminServicePackage> loadPackages() => const [];

  @override
  AdminSystemSettings loadSettings() => const AdminSystemSettings(
    hospitalName: 'RS Karitas Weetabula',
    hospitalAddress: 'Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT',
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
        .asyncMap((snap) async {
          final rows = <AdminOrder>[];
          for (final doc in snap.docs) {
            rows.add(await _orderFromDoc(doc));
          }
          return rows;
        });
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
            maxServiceRadiusKm: ((data['max_service_radius_km'] as num?) ?? 15)
                .toDouble(),
            pharmacyRatePerKm: ((data['pharmacy_rate_per_km'] as num?) ?? 3000)
                .toInt(),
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

  Stream<List<AdminStaffMember>> watchStaffMembers() {
    return _db
        .collection('users')
        .where('is_active', isEqualTo: true)
        .snapshots()
        .map((snap) {
          final members = <AdminStaffMember>[];
          for (final doc in snap.docs) {
            final data = doc.data();
            final role = UserRole.fromString(data['role'] as String?);
            if (role == null || (!role.isFieldStaff && role != UserRole.pharmacist)) {
              continue;
            }
            final fullName = ((data['full_name'] as String?) ?? '').trim();
            if (fullName.isEmpty) continue;
            members.add(
              AdminStaffMember(
                uid: doc.id,
                fullName: fullName,
                role: role,
              ),
            );
          }
          members.sort(
            (a, b) =>
                a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()),
          );
          return members;
        });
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
    final paymentRef = _db.collection('payments').doc(bookingId);

    batch.update(paymentRef, {
      'status': 'paid',
      'collected_by_uid': _currentUid,
      'paid_at': FieldValue.serverTimestamp(),
    });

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
    final resolvedUid = await _resolveStaffUid(
      staffUid: staffUid,
      staffName: staffName,
    );
    await _db.collection('bookings').doc(bookingId).update({
      'assigned_staff_uid': resolvedUid,
      'assigned_staff_name': staffName,
      'status': 'assigned',
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<String> _resolveStaffUid({
    required String staffUid,
    required String staffName,
    UserRole? role,
  }) async {
    final trimmedUid = staffUid.trim();
    if (trimmedUid.isNotEmpty && !trimmedUid.startsWith('staff-')) {
      final userDoc = await _db.collection('users').doc(trimmedUid).get();
      if (userDoc.exists) return trimmedUid;
    }

    final normalizedName = staffName.trim().toLowerCase();
    if (normalizedName.isEmpty) return trimmedUid;

    final usersSnap = await _db
        .collection('users')
        .where('is_active', isEqualTo: true)
        .get();
    String? fallbackNameMatch;
    for (final doc in usersSnap.docs) {
      final data = doc.data();
      final userRole = UserRole.fromString(data['role'] as String?);
      if (userRole == null ||
          (!userRole.isFieldStaff && userRole != UserRole.pharmacist)) {
        continue;
      }
      final fullName = ((data['full_name'] as String?) ?? '')
          .trim()
          .toLowerCase();
      if (fullName != normalizedName) continue;
      if (role == null || userRole == role) return doc.id;
      fallbackNameMatch ??= doc.id;
    }
    return fallbackNameMatch ?? trimmedUid;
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
    await _db.collection('service_packages').doc(packageId).update({
      'is_active': isActive,
    });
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

  Future<void> updateHospitalQrisPath(
    String path, {
    required String uid,
  }) async {
    if (_auth.currentUser?.uid != uid) {
      throw StateError('Sesi admin berubah. Masuk kembali lalu coba lagi.');
    }
    await _db.collection('system_settings').doc('global_config').set({
      'hospital_qris_image_url': path,
    }, SetOptions(merge: true));
  }

  Future<void> upsertPromo(AdminPromo promo) async {
    await _db.collection('promos').doc(promo.promoId).set({
      'promo_id': promo.promoId,
      'code': promo.code,
      'title': promo.title,
      'discount_type': promo.discountType,
      'discount_value': promo.discountValue,
      if (promo.maxDiscountAmount != null)
        'max_discount_amount': promo.maxDiscountAmount,
      'min_transaction': promo.minTransaction,
      'quota': promo.quota,
      'used_count': promo.usedCount,
      'applicable_categories': promo.applicableCategories,
      if (promo.validFrom != null)
        'valid_from': Timestamp.fromDate(promo.validFrom!),
      if (promo.validUntil != null)
        'valid_until': Timestamp.fromDate(promo.validUntil!),
      'is_active': promo.isActive,
    }, SetOptions(merge: true));
  }

  Future<void> setPromoActive(String promoId, bool isActive) async {
    await _db.collection('promos').doc(promoId).update({'is_active': isActive});
  }

  Future<void> createShift(AdminStaffShift shift) async {
    final resolvedUid = await _resolveStaffUid(
      staffUid: shift.staffUid,
      staffName: shift.staffName,
      role: shift.staffRole,
    );
    await _db.collection('staff_shifts').doc(shift.shiftId).set({
      'staff_uid': resolvedUid,
      'staff_name': shift.staffName,
      'staff_role': shift.staffRole.firestoreValue,
      'day_of_week': shift.dayOfWeek,
      'start_time': shift.startTime,
      'end_time': shift.endTime,
      'is_active': shift.isActive,
    });
  }

  Future<String> createInternalStaff({
    required String email,
    required String password,
    required String fullName,
    required String phoneNumber,
    required UserRole role,
  }) async {
    final callable = _functions.httpsCallable('createInternalUser');
    final result = await callable.call(<String, dynamic>{
      'email': email,
      'password': password,
      'fullName': fullName,
      'phoneNumber': phoneNumber,
      'role': role.firestoreValue,
    });
    final data = result.data;
    if (data is Map && data['uid'] is String) {
      return data['uid'] as String;
    }
    throw StateError('Cloud Function tidak mengembalikan UID petugas.');
  }

  Future<void> setShiftActive(String shiftId, bool isActive) async {
    await _db.collection('staff_shifts').doc(shiftId).update({
      'is_active': isActive,
    });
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

  Future<AdminOrder> _orderFromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data() ?? const <String, dynamic>{};
    final patientSnapshot =
        (data['patient_snapshot'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    final pricing =
        (data['pricing'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final paymentSummary =
        (data['payment_summary'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    final packageId = data['package_id'] as String?;
    String simrsServiceCode =
        (data['simrs_service_code'] as String?) ??
        (data['service_code'] as String?) ??
        '-';
    if (packageId != null && simrsServiceCode == '-') {
      final packageDoc = await _db
          .collection('service_packages')
          .doc(packageId)
          .get();
      simrsServiceCode =
          (packageDoc.data()?['simrs_service_code'] as String?) ?? '-';
    }
    final records = await _db
        .collection('medical_records')
        .where('booking_id', isEqualTo: doc.id)
        .orderBy('created_at', descending: true)
        .limit(1)
        .get();
    final recordData = records.docs.isEmpty ? null : records.docs.first.data();
    final icdNotes =
        data['icd_notes'] as String? ?? recordData?['icd_notes'] as String?;
    final clinicalSummary =
        data['clinical_summary'] as String? ??
        recordData?['clinical_notes'] as String?;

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
      categoryName:
          (data['category_name'] as String?) ??
          (data['category_id'] as String?) ??
          '',
      packageName: (data['package_name'] as String?) ?? '',
      simrsServiceCode: simrsServiceCode,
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
      clinicalSummary: clinicalSummary,
      icdNotes: icdNotes,
      vitalSigns: recordData?['vital_signs'] is Map
          ? Map<String, dynamic>.from(recordData!['vital_signs'] as Map)
          : null,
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
      categoryName:
          (data['category_name'] as String?) ??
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
      maxDiscountAmount: (data['max_discount_amount'] as num?)?.toInt(),
      applicableCategories:
          (data['applicable_categories'] as List<dynamic>?)
              ?.map((item) => item.toString())
              .toList() ??
          const ['all'],
      validFrom: data['valid_from'] is Timestamp
          ? (data['valid_from'] as Timestamp).toDate()
          : null,
      validUntil: data['valid_until'] is Timestamp
          ? (data['valid_until'] as Timestamp).toDate()
          : null,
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
