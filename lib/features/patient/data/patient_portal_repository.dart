import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/config/app_config.dart';
import '../../../core/storage/supabase_storage_service.dart';
import '../../pharmacist/domain/pharmacy_models.dart';
import '../domain/patient_models.dart';
import '../presentation/pharmacy_summary.dart';
import 'checkout_submission.dart';

/// Result of claiming a promo via the `claimPromo` Cloud Function.
class ClaimedPromoResult {
  const ClaimedPromoResult({
    required this.promoId,
    required this.code,
    required this.title,
    required this.discountAmount,
  });

  final String promoId;
  final String code;
  final String title;
  final int discountAmount;
}

/// Patient-scoped Firestore, Storage, and Cloud Functions repository.
class PatientPortalRepository {
  const PatientPortalRepository(this.uid);
  final String uid;

  static bool canPayBooking({required String status, String? approvalStatus}) =>
      status == 'waiting_payment' &&
      approvalStatus != 'pending_patient_approval';

  static String? _mapString(Object? value, String key) {
    if (value is! Map) return null;
    final result = value[key];
    return result is String ? result : null;
  }

  static void _validatePaymentAmount(
    Map<String, dynamic>? booking,
    int amount,
  ) {
    final pricing = booking?['pricing'];
    final expected = pricing is Map ? pricing['grand_total'] : null;
    final estimateAvailable =
        pricing is! Map || pricing['estimated_total_available'] != false;
    if (amount < 0 ||
        !estimateAvailable ||
        expected is! num ||
        !expected.isFinite ||
        expected < 0 ||
        expected != expected.toInt() ||
        expected.toInt() != amount) {
      throw StateError(
        'Nominal pembayaran tidak sesuai tagihan yang disetujui.',
      );
    }
  }

  static Map<String, dynamic> pharmacyItemPayload(
    PharmacyLine item,
    String id,
  ) => {
    'item_id': id,
    'item_name': item.name,
    'quantity': item.quantity,
    'unit': item.unit,
    'unit_price': item.price,
    'subtotal': item.subtotal,
  };

  static Map<String, dynamic> pharmacyPricingPayload({
    required int subtotal,
    required int deliveryFee,
    required int discount,
    required bool estimateAvailable,
  }) => {
    'service_subtotal': subtotal,
    'delivery_fee': deliveryFee,
    'discount_amount': discount,
    'grand_total': (subtotal + deliveryFee - discount).clamp(0, 1 << 30),
    'estimated_total_available': estimateAvailable,
  };

  FirebaseFirestore get _db {
    if (Firebase.apps.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Sesi Firebase tidak tersedia. Masuk kembali.');
    }
    return FirebaseFirestore.instance;
  }

  FirebaseFunctions get _functions {
    if (Firebase.apps.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Sesi Firebase tidak tersedia. Masuk kembali.');
    }
    return FirebaseFunctions.instanceFor(region: 'asia-southeast2');
  }

  // ---------------------------------------------------------------------------
  // Fase 2.1: Profil Pasien
  // ---------------------------------------------------------------------------

  Stream<Map<String, dynamic>?> profile() async* {
    yield* _db
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.data());
  }

  Future<void> updateProfile({
    required String fullName,
    required String phoneNumber,
    DateTime? birthDate,
    String? gender,
    String? noRmRs,
  }) async {
    final trimmedRm = noRmRs?.trim();
    await _db.collection('users').doc(uid).update({
      'full_name': fullName.trim(),
      'phone_number': phoneNumber.trim(),
      'birth_date': birthDate != null ? Timestamp.fromDate(birthDate) : null,
      'gender': (gender == 'L' || gender == 'P') ? gender : null,
      'no_rm_rs': (trimmedRm != null && trimmedRm.isNotEmpty)
          ? trimmedRm
          : null,
    });
  }

  // ---------------------------------------------------------------------------
  // Fase 2.2: Alamat Pasien & Validasi Radius Tambolaka
  // ---------------------------------------------------------------------------

  Stream<List<PatientAddress>> watchAddresses() async* {
    yield* _db
        .collection('users')
        .doc(uid)
        .collection('addresses')
        .snapshots()
        .map((snap) {
          final list = snap.docs.map((doc) {
            final d = doc.data();
            final geo = d['coordinates'];
            final lat = geo is GeoPoint
                ? geo.latitude
                : AppConfig.current.hospitalLatitude;
            final lng = geo is GeoPoint
                ? geo.longitude
                : AppConfig.current.hospitalLongitude;
            return PatientAddress(
              '${d['label'] ?? 'Alamat'}',
              '${d['full_address'] ?? ''}',
              lat,
              lng,
              id: doc.id,
              district: '${d['district'] ?? 'Kota Tambolaka'}',
              distanceFromRsKm:
                  (d['distance_from_rs_km'] as num?)?.toDouble() ?? 0,
              isPrimary: d['is_primary'] == true,
            );
          }).toList();
          list.sort((a, b) {
            if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
            return a.label.compareTo(b.label);
          });
          return list;
        });
  }

  Future<String> saveAddress({
    String? addressId,
    required String label,
    required String fullAddress,
    String district = 'Kota Tambolaka',
    required double latitude,
    required double longitude,
    bool isPrimary = false,
  }) async {
    final config = await loadGlobalConfig();
    final distance = distanceKm(
      config.hospitalLatitude,
      config.hospitalLongitude,
      latitude,
      longitude,
    );

    final col = _db.collection('users').doc(uid).collection('addresses');
    final docRef = (addressId != null && addressId.isNotEmpty)
        ? col.doc(addressId)
        : col.doc();

    final batch = _db.batch();
    if (isPrimary) {
      final existing = await col.where('is_primary', isEqualTo: true).get();
      for (final doc in existing.docs) {
        if (doc.id != docRef.id) {
          batch.update(doc.reference, {'is_primary': false});
        }
      }
    }

    batch.set(docRef, {
      'label': label.trim(),
      'full_address': fullAddress.trim(),
      'district': district.trim().isEmpty ? 'Kota Tambolaka' : district.trim(),
      'coordinates': GeoPoint(latitude, longitude),
      'distance_from_rs_km': double.parse(distance.toStringAsFixed(2)),
      'is_primary': isPrimary,
    }, SetOptions(merge: true));

    await batch.commit();
    return docRef.id;
  }

  Future<void> setPrimaryAddress(String addressId) async {
    final col = _db.collection('users').doc(uid).collection('addresses');
    final existing = await col.get();
    final batch = _db.batch();
    for (final doc in existing.docs) {
      batch.update(doc.reference, {'is_primary': doc.id == addressId});
    }
    await batch.commit();
  }

  Future<void> deleteAddress(String addressId) async {
    await _db
        .collection('users')
        .doc(uid)
        .collection('addresses')
        .doc(addressId)
        .delete();
  }

  // ---------------------------------------------------------------------------
  // Fase 2.3: Katalog, Pengaturan Publik, Promo & Rekam Medis Pasien
  // ---------------------------------------------------------------------------

  Stream<List<PatientCategory>> watchCategories() async* {
    yield* _db
        .collection('service_categories')
        .where('is_active', isEqualTo: true)
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return PatientCategory(
              id: doc.id,
              name: '${d['name'] ?? doc.id}',
              slug: '${d['slug'] ?? doc.id}',
              requiredStaffRole: '${d['required_staff_role'] ?? ''}',
              iconUrl: '${d['icon_url'] ?? ''}',
              isActive: d['is_active'] != false,
            );
          }).toList(),
        );
  }

  Stream<List<PatientPackage>> packages(String category) async* {
    yield* _db
        .collection('service_packages')
        .where('category_id', isEqualTo: category)
        .where('is_active', isEqualTo: true)
        .snapshots()
        .map(
          (snap) => snap.docs
              .where((doc) => doc.data()['is_active'] == true)
              .map((doc) {
                final d = doc.data();
                final needs = d['requires_prescription'] == true;
                final pkgName =
                    (d['name'] as String?) ??
                    (d['package_name'] as String?) ??
                    'Paket layanan';
                return PatientPackage(
                  doc.id,
                  category,
                  pkgName,
                  '${d['description'] ?? ''}',
                  category == 'fisioterapi'
                      ? 'Surat rujukan/pengantar'
                      : category == 'lab'
                      ? 'Formulir permintaan lab/pengantar dokter'
                      : needs
                      ? 'Resep dokter'
                      : '',
                  category == 'farmasi'
                      ? null
                      : (d['base_price'] as num?)?.toInt(),
                  simrsCode: '${d['simrs_service_code'] ?? ''}',
                );
              })
              .toList(),
        );
  }

  Future<PatientGlobalConfig> loadGlobalConfig() async {
    final doc = await _db
        .collection('system_settings')
        .doc('global_config')
        .get();
    return _globalConfigFromMap(doc.data());
  }

  Stream<PatientGlobalConfig> watchGlobalConfig() async* {
    yield* _db
        .collection('system_settings')
        .doc('global_config')
        .snapshots()
        .map((doc) => _globalConfigFromMap(doc.data()));
  }

  PatientGlobalConfig _globalConfigFromMap(Map<String, dynamic>? d) {
    final fallback = AppConfig.current;
    if (d == null) {
      return PatientGlobalConfig(
        hospitalName: fallback.hospitalName,
        hospitalAddress: 'Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya',
        hospitalLatitude: fallback.hospitalLatitude,
        hospitalLongitude: fallback.hospitalLongitude,
        maxServiceRadiusKm: fallback.defaultMaxServiceRadiusKm,
        pharmacyRatePerKm: fallback.defaultPharmacyRatePerKm,
        emergencyPhone: fallback.emergencyPhone,
        infoPhone: fallback.infoPhone,
      );
    }
    final geo = d['hospital_coordinates'];
    return PatientGlobalConfig(
      hospitalName: '${d['hospital_name'] ?? fallback.hospitalName}',
      hospitalAddress: '${d['hospital_address'] ?? ''}',
      hospitalLatitude: geo is GeoPoint
          ? geo.latitude
          : fallback.hospitalLatitude,
      hospitalLongitude: geo is GeoPoint
          ? geo.longitude
          : fallback.hospitalLongitude,
      maxServiceRadiusKm:
          (d['max_service_radius_km'] as num?)?.toDouble() ??
          fallback.defaultMaxServiceRadiusKm,
      pharmacyRatePerKm:
          (d['pharmacy_rate_per_km'] as num?)?.toInt() ??
          fallback.defaultPharmacyRatePerKm,
      emergencyPhone: '${d['emergency_phone'] ?? fallback.emergencyPhone}',
      infoPhone: '${d['info_phone'] ?? fallback.infoPhone}',
      hospitalQrisImageUrl: '${d['hospital_qris_image_url'] ?? ''}',
    );
  }

  Stream<List<PatientPromo>> watchActivePromos() async* {
    yield* _db
        .collection('promos')
        .where('is_active', isEqualTo: true)
        .snapshots()
        .map((snap) {
          final now = DateTime.now();
          return snap.docs
              .map((doc) {
                final d = doc.data();
                final fromTs = d['valid_from'];
                final untilTs = d['valid_until'];
                return PatientPromo(
                  id: doc.id,
                  code: '${d['code'] ?? ''}',
                  title: '${d['title'] ?? ''}',
                  discountType: '${d['discount_type'] ?? 'fixed_amount'}',
                  discountValue: (d['discount_value'] as num?)?.toInt() ?? 0,
                  maxDiscountAmount: (d['max_discount_amount'] as num?)
                      ?.toInt(),
                  minTransaction: (d['min_transaction'] as num?)?.toInt() ?? 0,
                  applicableCategories:
                      (d['applicable_categories'] as List<dynamic>?)
                          ?.map((e) => '$e')
                          .toList() ??
                      const ['all'],
                  quota: (d['quota'] as num?)?.toInt() ?? 0,
                  usedCount: (d['used_count'] as num?)?.toInt() ?? 0,
                  validFrom: fromTs is Timestamp
                      ? fromTs.toDate()
                      : now.subtract(const Duration(days: 1)),
                  validUntil: untilTs is Timestamp
                      ? untilTs.toDate()
                      : now.add(const Duration(days: 30)),
                  isActive: d['is_active'] == true,
                );
              })
              .where((promo) => promo.isCurrentlyValid(now))
              .toList();
        });
  }

  Stream<List<Map<String, dynamic>>> patientDocuments(
    String collection,
  ) async* {
    if (collection != 'bookings' && collection != 'medical_records') {
      throw ArgumentError('Koleksi tidak didukung');
    }
    yield* _db
        .collection(collection)
        .where('patient_uid', isEqualTo: uid)
        .snapshots()
        .map((snap) {
          final rows = snap.docs
              .map((doc) => <String, dynamic>{...doc.data(), '_id': doc.id})
              .toList();
          int time(Map<String, dynamic> row) => (row['created_at'] is Timestamp)
              ? (row['created_at'] as Timestamp).millisecondsSinceEpoch
              : 0;
          rows.sort((a, b) => time(b).compareTo(time(a)));
          return rows;
        });
  }

  Stream<Map<String, dynamic>?> booking(String id) async* {
    yield* _db.collection('bookings').doc(id).snapshots().map((doc) {
      final data = doc.data();
      return data == null || data['patient_uid'] != uid ? null : data;
    });
  }

  // Called only for a verified booking returned by booking() for this patient.
  Stream<List<Map<String, dynamic>>> pharmacyItems(String bookingId) {
    return _db
        .collection('bookings')
        .doc(bookingId)
        .collection('pharmacy_items')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => doc.data()).toList());
  }

  // ---------------------------------------------------------------------------
  // Fase 3.1 & 3.2: Booking, Upload Dokumen, Promo & Pembayaran
  // ---------------------------------------------------------------------------

  Future<String> _upload(
    String folder,
    String bookingId,
    CheckoutFile file,
  ) async {
    if (Firebase.apps.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Sesi Firebase tidak tersedia. Masuk kembali.');
    }
    final requestedPath = '$folder/$uid/$bookingId/${file.name}';
    final storage = SupabaseStorageService(
      tokenProvider: () async => FirebaseAuth.instance.currentUser?.uid == uid
          ? FirebaseAuth.instance.currentUser?.getIdToken()
          : null,
    );
    try {
      final result = await storage.uploadFile(
        path: requestedPath,
        bytes: file.bytes,
        fileName: file.name,
        contentType: file.contentType,
      );
      if (!result.success ||
          result.path.trim().isEmpty ||
          result.path != requestedPath) {
        throw const StorageApiException(
          code: 'invalid_response',
          message: 'Path upload dari server tidak valid.',
        );
      }
      return result.path;
    } finally {
      storage.dispose();
    }
  }

  Future<String> uploadPrescription({
    required String bookingId,
    required String fileName,
    required Uint8List bytes,
  }) => _upload('prescriptions', bookingId, checkoutFile(fileName, bytes));

  Future<bool> prescriptionObjectExists({
    required String bookingId,
    required String path,
  }) async {
    if (Firebase.apps.isEmpty ||
        FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Sesi Firebase tidak tersedia. Masuk kembali.');
    }
    final segments = path.split('/');
    if (segments.length != 4 ||
        segments[0] != 'prescriptions' ||
        segments[1] != uid ||
        segments[2] != bookingId ||
        segments[3].isEmpty) {
      throw const FormatException('Path resep pada booking tidak valid.');
    }
    final storage = SupabaseStorageService(
      tokenProvider: () async => FirebaseAuth.instance.currentUser?.uid == uid
          ? FirebaseAuth.instance.currentUser?.getIdToken()
          : null,
    );
    try {
      final result = await storage.getSignedUrl(path: path);
      if (result.path != path) {
        throw const StorageApiException(
          code: 'invalid_response',
          message: 'Path file dari server tidak sesuai.',
        );
      }
      return true;
    } on StorageApiException catch (error) {
      if (error.statusCode == 404) return false;
      rethrow;
    } finally {
      storage.dispose();
    }
  }

  Future<String> retryPrescriptionUpload({
    required String bookingId,
    required Uint8List bytes,
  }) async {
    final booking = await _db.collection('bookings').doc(bookingId).get();
    final data = booking.data();
    if (!booking.exists || data?['patient_uid'] != uid) {
      throw StateError('Pesanan tidak tersedia untuk akun ini.');
    }
    final path = data?['prescription_url'];
    if (path is! String) {
      throw const FormatException('Path resep untuk retry tidak tersedia.');
    }
    final segments = path.split('/');
    if (segments.length != 4 ||
        segments[0] != 'prescriptions' ||
        segments[1] != uid ||
        segments[2] != bookingId ||
        segments[3].isEmpty) {
      throw const FormatException('Path resep pada booking tidak valid.');
    }
    final file = checkoutFile(segments[3], bytes);
    if (file.name != segments[3]) {
      throw const FormatException('Nama file resep tersimpan tidak valid.');
    }
    return _upload('prescriptions', bookingId, file);
  }

  Future<String> uploadPaymentProof({
    required String bookingId,
    required String fileName,
    required Uint8List bytes,
  }) => _upload('payment_proofs', bookingId, checkoutFile(fileName, bytes));

  Future<ClaimedPromoResult> claimPromo({
    String? promoId,
    String? promoCode,
    required String categoryId,
    required int subtotal,
  }) async {
    final callable = _functions.httpsCallable('claimPromo');
    final response = await callable.call<Map<String, dynamic>>({
      if (promoId != null && promoId.isNotEmpty) 'promoId': promoId,
      if (promoCode != null && promoCode.isNotEmpty) 'promoCode': promoCode,
      'categoryId': categoryId,
      'subtotal': subtotal,
    });
    final data = response.data;
    return ClaimedPromoResult(
      promoId: '${data['promoId'] ?? promoId ?? ''}',
      code: '${data['code'] ?? promoCode ?? ''}',
      title: '${data['title'] ?? ''}',
      discountAmount: (data['discountAmount'] as num?)?.toInt() ?? 0,
    );
  }

  /// Creates a booking document (Alur A or Alur B) and, for Alur A, its payment record.
  Future<String> createBooking({
    required PatientPackage package,
    required PatientAddress address,
    required DateTime scheduledAt,
    String? patientNotes,
    String? prescriptionFileName,
    Uint8List? prescriptionBytes,
    PatientPromo? promo,
    String paymentMethod = 'cod', // 'cod' | 'qris'
    List<PharmacyLine> pharmacyItems = const [],
  }) async {
    final document = package.needsDocument
        ? checkoutFile(prescriptionFileName, prescriptionBytes)
        : null;
    final config = await loadGlobalConfig();
    final normalizedPaymentMethod = paymentMethod.toLowerCase();
    if (normalizedPaymentMethod != 'cod' && normalizedPaymentMethod != 'qris') {
      throw ArgumentError.value(paymentMethod, 'paymentMethod');
    }
    if (normalizedPaymentMethod == 'qris' &&
        config.hospitalQrisImageUrl.trim().isEmpty) {
      throw StateError('QRIS belum tersedia. Pilih COD untuk melanjutkan.');
    }
    final distance = distanceKm(
      config.hospitalLatitude,
      config.hospitalLongitude,
      address.latitude,
      address.longitude,
    );
    if (!isWithinServiceRadius(distance, config.maxServiceRadiusKm)) {
      throw StateError(
        'Alamat berada di luar radius layanan (${distance.toStringAsFixed(1)} km > ${config.maxServiceRadiusKm} km).',
      );
    }

    final userDoc = await _db.collection('users').doc(uid).get();
    final userData = userDoc.data() ?? const <String, dynamic>{};

    final bookingRef = _db.collection('bookings').doc();
    final bookingId = bookingRef.id;
    final bookingNumber = generateBookingNumber(DateTime.now());

    final prescriptionUrl = document == null
        ? null
        : 'prescriptions/$uid/$bookingId/${document.name}';

    final isPharmacy = package.isPharmacy;
    final deliveryFee = isPharmacy
        ? shippingCost(distance, config.pharmacyRatePerKm)
        : 0;
    final serviceSubtotal = isPharmacy
        ? PharmacySelection.request(pharmacyItems).subtotal ?? 0
        : (package.price ?? 0);

    int discountAmount = 0;
    String? claimedPromoId;
    if (!isPharmacy && promo != null) {
      final claimed = await claimPromo(
        promoId: promo.id,
        categoryId: package.category,
        subtotal: serviceSubtotal,
      );
      discountAmount = claimed.discountAmount;
      claimedPromoId = claimed.promoId;
    }

    final grandTotal = (serviceSubtotal + deliveryFee - discountAmount).clamp(
      0,
      1 << 30,
    );
    final itemSnapshots = [
      for (final (index, item) in pharmacyItems.indexed)
        pharmacyItemPayload(
          item,
          item.itemId.isEmpty ? 'request-$index' : item.itemId,
        ),
    ];

    final String initialStatus;
    if (isPharmacy) {
      initialStatus = 'pending_verification';
    } else if (package.needsDocument || prescriptionUrl != null) {
      initialStatus = 'pending_verification';
    } else if (paymentMethod == 'qris') {
      initialStatus = 'waiting_payment';
    } else {
      initialStatus = 'searching_staff';
    }

    final batch = _db.batch();
    batch.set(bookingRef, {
      'booking_number': bookingNumber,
      'patient_uid': uid,
      'patient_snapshot': {
        'full_name': '${userData['full_name'] ?? 'Pasien Karitas'}',
        'phone_number': '${userData['phone_number'] ?? ''}',
        'no_rm_rs': userData['no_rm_rs'],
      },
      'address_snapshot': {
        'full_address': address.fullAddress,
        'district': address.district,
        'coordinates': GeoPoint(address.latitude, address.longitude),
        'distance_from_rs_km': double.parse(distance.toStringAsFixed(2)),
      },
      'category_id': package.category,
      'package_id': package.id,
      'package_name': package.name,
      'scheduled_at': Timestamp.fromDate(scheduledAt),
      'patient_notes': (patientNotes != null && patientNotes.trim().isNotEmpty)
          ? patientNotes.trim()
          : null,
      // The path is persisted with the booking so the exact same target can be
      // retried after restart. Storage access requires the booking to exist.
      'prescription_url': prescriptionUrl,
      'is_prescription_verified': false,
      'verified_by_uid': null,
      'assigned_staff_uid': null,
      'assigned_staff_name': null,
      'courier_uid': null,
      'courier_name': null,
      'pharmacy_patient_type': isPharmacy
          ? resolvePharmacyPatientType(package.id)
          : null,
      'status': initialStatus,
      'promo_id': claimedPromoId,
      'pricing': isPharmacy
          ? pharmacyPricingPayload(
              subtotal: serviceSubtotal,
              deliveryFee: deliveryFee,
              discount: discountAmount,
              estimateAvailable:
                  PharmacySelection.request(pharmacyItems).subtotal != null,
            )
          : {
              'service_subtotal': serviceSubtotal,
              'delivery_fee': deliveryFee,
              'discount_amount': discountAmount,
              'grand_total': grandTotal,
            },
      if (isPharmacy) 'pharmacy_items_snapshot': itemSnapshots,
      'payment_summary': {
        'method': normalizedPaymentMethod,
        'status': 'unpaid',
      },
      'is_exported_to_simrs': false,
      'created_at': FieldValue.serverTimestamp(),
      'updated_at': FieldValue.serverTimestamp(),
    });

    if (isPharmacy) {
      for (final row in itemSnapshots) {
        final itemId = row['item_id'] as String;
        final itemRef = bookingRef.collection('pharmacy_items').doc(itemId);
        batch.set(itemRef, row);
      }
    }

    if (!isPharmacy) {
      final paymentRef = _db.collection('payments').doc(bookingId);
      batch.set(
        paymentRef,
        _buildPaymentPayload(
          bookingId: bookingId,
          method: paymentMethod,
          amount: grandTotal,
        ),
      );
    }

    await batch.commit();

    return bookingId;
  }

  /// Builds the Firestore payload for `payments/{bookingId}`.
  static Map<String, dynamic> buildPaymentPayload({
    required String bookingId,
    required String patientUid,
    required String method,
    required int amount,
    String? qrisProofUrl,
    Object? createdAt,
  }) {
    final normalizedMethod = method.toLowerCase() == 'qris' ? 'qris' : 'cod';
    final status = (normalizedMethod == 'qris' && qrisProofUrl != null)
        ? 'pending_verification'
        : 'unpaid';

    return {
      'booking_id': bookingId,
      'patient_uid': patientUid,
      'method': normalizedMethod,
      'amount': amount,
      'status': status,
      'qris_proof_url': normalizedMethod == 'qris' ? qrisProofUrl : null,
      'collected_by_uid': null,
      'paid_at': null,
      'created_at': createdAt ?? FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> _buildPaymentPayload({
    required String bookingId,
    required String method,
    required int amount,
    String? qrisProofUrl,
  }) {
    return buildPaymentPayload(
      bookingId: bookingId,
      patientUid: uid,
      method: method,
      amount: amount,
      qrisProofUrl: qrisProofUrl,
    );
  }

  Future<String> createPayment({
    required String bookingId,
    required String method,
    required int amount,
    String? qrisProofUrl,
  }) async {
    final normalized = method.toLowerCase();
    if ((normalized != 'cod' && normalized != 'qris') || amount < 0) {
      throw ArgumentError('Metode atau nominal pembayaran tidak valid.');
    }
    if (qrisProofUrl != null) {
      throw StateError('Gunakan submitQrisPaymentProof untuk mengirim bukti.');
    }
    final bookingRef = _db.collection('bookings').doc(bookingId);
    final paymentRef = _db.collection('payments').doc(bookingId);
    final configRef = _db.collection('system_settings').doc('global_config');
    await _db.runTransaction((transaction) async {
      final booking = await transaction.get(bookingRef);
      final existing = await transaction.get(paymentRef);
      final config = normalized == 'qris'
          ? await transaction.get(configRef)
          : null;
      final data = booking.data();
      if (data?['patient_uid'] != uid ||
          !canPayBooking(
            status: _mapString(data, 'status') ?? '',
            approvalStatus: _mapString(data?['pharmacy_approval'], 'status'),
          )) {
        throw StateError('Pesanan belum disetujui untuk pembayaran.');
      }
      _validatePaymentAmount(data, amount);
      final qrisUrl = config?.data()?['hospital_qris_image_url'];
      if (normalized == 'qris' &&
          (qrisUrl is! String || qrisUrl.trim().isEmpty)) {
        throw StateError('QRIS belum tersedia. Pilih COD untuk melanjutkan.');
      }
      if (existing.exists) {
        final current = existing.data() ?? const <String, dynamic>{};
        if (current['method'] == normalized &&
            current['amount'] == amount &&
            current['status'] == 'unpaid') {
          return;
        }
        throw StateError('Pembayaran untuk pesanan ini sudah tercatat.');
      }
      transaction.set(
        paymentRef,
        _buildPaymentPayload(
          bookingId: bookingId,
          method: normalized,
          amount: amount,
          qrisProofUrl: qrisProofUrl,
        ),
      );
      transaction.update(bookingRef, {
        'payment_summary.method': normalized,
        'payment_summary.status': 'unpaid',
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
    return paymentRef.id;
  }

  Future<void> submitQrisPaymentProof({
    required String bookingId,
    required int amount,
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (amount < 0) throw ArgumentError.value(amount, 'amount');
    final proofUrl = await uploadPaymentProof(
      bookingId: bookingId,
      fileName: fileName,
      bytes: bytes,
    );

    final bookingRef = _db.collection('bookings').doc(bookingId);
    final paymentRef = _db.collection('payments').doc(bookingId);
    final configRef = _db.collection('system_settings').doc('global_config');
    await _db.runTransaction((transaction) async {
      final booking = await transaction.get(bookingRef);
      final existing = await transaction.get(paymentRef);
      final config = await transaction.get(configRef);
      final data = booking.data();
      if (data?['patient_uid'] != uid ||
          !canPayBooking(
            status: _mapString(data, 'status') ?? '',
            approvalStatus: _mapString(data?['pharmacy_approval'], 'status'),
          )) {
        throw StateError('Pesanan belum disetujui untuk pembayaran.');
      }
      _validatePaymentAmount(data, amount);
      final qrisUrl = config.data()?['hospital_qris_image_url'];
      if (qrisUrl is! String || qrisUrl.trim().isEmpty) {
        throw StateError('QRIS belum tersedia. Pilih COD untuk melanjutkan.');
      }
      if (existing.exists && existing.data()?['status'] == 'paid') {
        throw StateError('Pembayaran pesanan ini sudah lunas.');
      }
      _upsertPaymentInTransaction(
        transaction: transaction,
        paymentRef: paymentRef,
        existing: existing,
        bookingId: bookingId,
        method: 'qris',
        amount: amount,
        qrisProofUrl: proofUrl,
      );
      transaction.update(bookingRef, {
        'payment_summary.method': 'qris',
        'payment_summary.status': 'pending_check',
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> selectCodPaymentForBooking({
    required String bookingId,
    required int amount,
  }) async {
    if (amount < 0) throw ArgumentError.value(amount, 'amount');
    final bookingRef = _db.collection('bookings').doc(bookingId);
    final paymentRef = _db.collection('payments').doc(bookingId);
    await _db.runTransaction((transaction) async {
      final booking = await transaction.get(bookingRef);
      final existing = await transaction.get(paymentRef);
      final data = booking.data();
      if (data?['patient_uid'] != uid ||
          !canPayBooking(
            status: _mapString(data, 'status') ?? '',
            approvalStatus: _mapString(data?['pharmacy_approval'], 'status'),
          )) {
        throw StateError('Pesanan belum disetujui untuk pembayaran.');
      }
      _validatePaymentAmount(data, amount);
      if (existing.exists && existing.data()?['status'] == 'paid') {
        throw StateError('Pembayaran pesanan ini sudah lunas.');
      }
      _upsertPaymentInTransaction(
        transaction: transaction,
        paymentRef: paymentRef,
        existing: existing,
        bookingId: bookingId,
        method: 'cod',
        amount: amount,
      );
      final categoryId = _mapString(data, 'category_id') ?? '';
      final currentStatus = _mapString(data, 'status') ?? '';
      final bookingUpdate = <String, dynamic>{
        'payment_summary.method': 'cod',
        'payment_summary.status': 'unpaid',
        'updated_at': FieldValue.serverTimestamp(),
      };
      if (currentStatus == 'waiting_payment') {
        bookingUpdate['status'] =
            categoryId == 'farmasi' ? 'ready_to_pack' : 'searching_staff';
      }
      transaction.update(bookingRef, bookingUpdate);
    });
  }

  void _upsertPaymentInTransaction({
    required Transaction transaction,
    required DocumentReference<Map<String, dynamic>> paymentRef,
    required DocumentSnapshot<Map<String, dynamic>> existing,
    required String bookingId,
    required String method,
    required int amount,
    String? qrisProofUrl,
  }) {
    if (!existing.exists) {
      transaction.set(
        paymentRef,
        _buildPaymentPayload(
          bookingId: bookingId,
          method: method,
          amount: amount,
          qrisProofUrl: qrisProofUrl,
        ),
      );
      return;
    }
    final normalizedMethod = method.toLowerCase() == 'qris' ? 'qris' : 'cod';
    final status = (normalizedMethod == 'qris' && qrisProofUrl != null)
        ? 'pending_verification'
        : 'unpaid';
    transaction.update(paymentRef, {
      'method': normalizedMethod,
      'qris_proof_url': normalizedMethod == 'qris' ? qrisProofUrl : null,
      'status': status,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> approvePharmacyChange(
    String bookingId, {
    required String proposalId,
    required int proposalVersion,
    String? paymentMethod,
  }) async {
    final bookingRef = _db.collection('bookings').doc(bookingId);
    final paymentRef = _db.collection('payments').doc(bookingId);
    final configRef = _db.collection('system_settings').doc('global_config');
    await _db.runTransaction((transaction) async {
      final snap = await transaction.get(bookingRef);
      final paymentSnap = await transaction.get(paymentRef);
      final configSnap = await transaction.get(configRef);
      final data = snap.data();
      final approval = data?['pharmacy_approval'];
      if (data?['patient_uid'] != uid ||
          data?['status'] != 'pending_patient_approval') {
        throw StateError('Perubahan pesanan tidak menunggu persetujuan.');
      }
      if (!PharmacyApprovalProposal.isCurrentPending(
        approval,
        proposalId,
        proposalVersion,
      )) {
        throw StateError('Usulan berubah. Muat ulang rincian terbaru.');
      }
      final proposal = PharmacyApprovalProposal.tryParse(approval);
      if (proposal == null) {
        throw StateError(
          'Rincian usulan tidak valid. Minta Farmasi memeriksa ulang.',
        );
      }
      final oldRows = (approval['previous_items'] as List).cast<Map>();
      final itemCollection = bookingRef.collection('pharmacy_items');
      for (final row in oldRows) {
        final itemId = row['item_id'] as String;
        final itemRef = itemCollection.doc(itemId);
        final itemSnap = await transaction.get(itemRef);
        final active = itemSnap.data();
        if (active == null ||
            active['item_name'] != row['item_name'] ||
            active['quantity'] != row['quantity'] ||
            active['unit'] != row['unit'] ||
            active['unit_price'] != row['unit_price'] ||
            active['subtotal'] != row['subtotal']) {
          throw StateError('Item pesanan berubah. Muat ulang rincian terbaru.');
        }
      }
      final storedMethod =
          _mapString(data?['payment_summary'], 'method') ?? 'cod';
      final method = (paymentMethod ?? storedMethod).toLowerCase();
      if (method != 'cod' && method != 'qris') {
        throw StateError('Metode pembayaran tidak valid.');
      }
      final qrisUrl = configSnap.data()?['hospital_qris_image_url'];
      if (method == 'qris' && (qrisUrl is! String || qrisUrl.trim().isEmpty)) {
        throw StateError('QRIS belum tersedia. Pilih COD secara eksplisit.');
      }
      if (paymentSnap.exists && paymentSnap.data()?['status'] == 'paid') {
        throw StateError('Pesanan sudah memiliki pembayaran lunas.');
      }
      final newRows = [
        for (final item in proposal.proposedItems)
          pharmacyItemPayload(
            PharmacyLine(
              item.itemName,
              item.unit,
              item.quantity,
              price: item.unitPrice,
              subtotal: item.subtotal,
              itemId: item.itemId,
            ),
            item.itemId,
          ),
      ];
      final newIds = newRows.map((row) => row['item_id']).toSet();
      for (final row in oldRows) {
        final itemId = row['item_id'] as String;
        if (!newIds.contains(itemId)) {
          transaction.delete(itemCollection.doc(itemId));
        }
      }
      for (final row in newRows) {
        transaction.set(itemCollection.doc(row['item_id'] as String), row);
      }
      final archived = Map<String, dynamic>.from(approval)
        ..['status'] = 'approved'
        ..['resolved_at'] = FieldValue.serverTimestamp();
      transaction.set(
        bookingRef.collection('pharmacy_proposals').doc(proposalId),
        archived,
      );
      transaction.update(bookingRef, {
        'pricing': proposal.proposedPricing,
        'pharmacy_items_snapshot': newRows,
        'is_prescription_verified': true,
        'pharmacy_approval': archived,
        'status': 'waiting_payment',
        'payment_summary.status': 'unpaid',
        'payment_summary.method': method,
        'updated_at': FieldValue.serverTimestamp(),
      });
      transaction.set(
        paymentRef,
        _buildPaymentPayload(
          bookingId: bookingId,
          method: method,
          amount: proposal.proposedTotal,
        ),
      );
    });
  }

  Future<void> rejectPharmacyChange(
    String bookingId, {
    required String proposalId,
    required int proposalVersion,
  }) async {
    final ref = _db.collection('bookings').doc(bookingId);
    final paymentRef = _db.collection('payments').doc(bookingId);
    await _db.runTransaction((transaction) async {
      final snap = await transaction.get(ref);
      final paymentSnap = await transaction.get(paymentRef);
      final data = snap.data();
      final approval = data?['pharmacy_approval'];
      if (data?['patient_uid'] != uid ||
          data?['status'] != 'pending_patient_approval') {
        throw StateError('Perubahan pesanan tidak menunggu persetujuan.');
      }
      if (!PharmacyApprovalProposal.isCurrentPending(
        approval,
        proposalId,
        proposalVersion,
      )) {
        throw StateError('Usulan berubah. Muat ulang rincian terbaru.');
      }
      if (paymentSnap.exists) {
        final payment = paymentSnap.data() ?? const <String, dynamic>{};
        if (payment['booking_id'] != bookingId) {
          throw StateError('Dokumen pembayaran tidak cocok dengan booking.');
        }
        if (payment['status'] == 'paid') {
          throw StateError('Booking sudah memiliki pembayaran lunas.');
        }
        transaction.update(paymentRef, {
          'status': 'voided',
          'void_reason': 'patient_rejected_change',
          'voided_proposal_id': proposalId,
          'voided_proposal_version': proposalVersion,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
      final archived = Map<String, dynamic>.from(approval)
        ..['status'] = 'rejected'
        ..['resolved_at'] = FieldValue.serverTimestamp();
      transaction.set(
        ref.collection('pharmacy_proposals').doc(proposalId),
        archived,
      );
      transaction.update(ref, {
        'pharmacy_approval': archived,
        'status': 'patient_rejected_change',
        if (paymentSnap.exists) 'payment_summary.status': 'voided',
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<Map<String, dynamic>?> watchBookingPayment(String bookingId) {
    return _db
        .collection('payments')
        .doc(bookingId)
        .snapshots()
        .map((doc) => doc.data());
  }
}
