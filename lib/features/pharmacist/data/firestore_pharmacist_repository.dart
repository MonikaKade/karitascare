import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../staff/domain/staff_models.dart';
import '../domain/pharmacy_models.dart';
import 'pharmacist_repository.dart';

/// Firestore & Cloud Functions implementation of [PharmacistRepository].
class FirestorePharmacistRepository implements PharmacistRepository {
  FirestorePharmacistRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
  })  : _db = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _functions =
            functions ?? FirebaseFunctions.instanceFor(region: 'asia-southeast2');

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;

  String? get _currentUid => _auth.currentUser?.uid;

  @override
  List<PharmacyOrder> loadInitialOrders() => const [];

  Stream<List<PharmacyOrder>> watchOrders() {
    final uid = _currentUid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('users')
        .doc(uid)
        .snapshots()
        .asyncExpand((userDoc) {
          final role = userDoc.data()?['role'] as String?;
          final active = userDoc.data()?['is_active'] == true;
          if (!active || role == null) return const Stream.empty();
          if (role == 'pharmacist') {
            return _db
                .collection('bookings')
                .where('category_id', isEqualTo: 'farmasi')
                .orderBy('created_at', descending: true)
                .snapshots()
                .asyncMap(_ordersFromSnapshot);
          }
          if (role == 'courier') {
            return _db
                .collection('bookings')
                .where('courier_uid', isEqualTo: uid)
                .orderBy('scheduled_at')
                .snapshots()
                .asyncMap(_ordersFromSnapshot);
          }
          return const Stream.empty();
        });
  }

  Future<List<PharmacyOrder>> _ordersFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) async {
    final orders = <PharmacyOrder>[];
    for (final doc in snap.docs) {
      final itemsSnap =
          await doc.reference.collection('pharmacy_items').get();
      final items = itemsSnap.docs.map((itemDoc) {
        final d = itemDoc.data();
        return PharmacyItem(
          itemId: itemDoc.id,
          itemName: (d['item_name'] as String?) ?? '',
          quantity: ((d['quantity'] as num?) ?? 1).toInt(),
          unit: (d['unit'] as String?) ?? 'Item',
          unitPrice: ((d['unit_price'] as num?) ?? 0).toInt(),
        );
      }).toList();
      orders.add(_orderFromDoc(doc, items));
    }
    return orders;
  }

  @override
  void saveVerifiedBill(String bookingId, List<PharmacyItem> items) {
    unawaited(_saveVerifiedBillAsync(bookingId, items));
  }

  Future<void> _saveVerifiedBillAsync(
    String bookingId,
    List<PharmacyItem> items,
  ) async {
    final bookingRef = _db.collection('bookings').doc(bookingId);
    final bookingSnap = await bookingRef.get();
    final pricing =
        (bookingSnap.data()?['pricing'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final deliveryFee = ((pricing['delivery_fee'] as num?) ?? 0).toInt();
    final discountAmount = ((pricing['discount_amount'] as num?) ?? 0).toInt();

    final serviceSubtotal = items.fold<int>(
      0,
      (total, item) => total + item.subtotal,
    );
    final rawTotal = serviceSubtotal + deliveryFee - discountAmount;
    final grandTotal = rawTotal < 0 ? 0 : rawTotal;

    final batch = _db.batch();
    final existingItems = await bookingRef.collection('pharmacy_items').get();
    for (final doc in existingItems.docs) {
      batch.delete(doc.reference);
    }

    for (final item in items) {
      final itemRef = bookingRef.collection('pharmacy_items').doc(item.itemId);
      batch.set(itemRef, {
        'item_name': item.itemName,
        'quantity': item.quantity,
        'unit': item.unit,
        'unit_price': item.unitPrice,
        'subtotal': item.subtotal,
      });
    }

    batch.update(bookingRef, {
      'pricing.service_subtotal': serviceSubtotal,
      'pricing.grand_total': grandTotal,
      'is_prescription_verified': true,
      'verified_by_uid': _currentUid,
      'status': 'waiting_payment',
      'updated_at': FieldValue.serverTimestamp(),
    });

    await batch.commit();
  }

  @override
  void rejectOrder(String bookingId, String reason) {
    unawaited(
      _db.collection('bookings').doc(bookingId).update({
        'status': 'cancelled',
        'rejection_reason': reason,
        'verified_by_uid': _currentUid,
        'updated_at': FieldValue.serverTimestamp(),
      }),
    );
  }

  @override
  void triggerCourierAutoMatch(String bookingId) {
    unawaited(_triggerCourierAutoMatchAsync(bookingId));
  }

  Future<void> _triggerCourierAutoMatchAsync(String bookingId) async {
    await _db.collection('bookings').doc(bookingId).update({
      'status': 'searching_staff',
      'updated_at': FieldValue.serverTimestamp(),
    });
    final callable = _functions.httpsCallable('autoAssignCourier');
    await callable.call(<String, dynamic>{'bookingId': bookingId});
  }

  @override
  void advanceCourierStatus(String bookingId) {
    unawaited(_advanceCourierStatusAsync(bookingId));
  }

  Future<void> _advanceCourierStatusAsync(String bookingId) async {
    final ref = _db.collection('bookings').doc(bookingId);
    final snap = await ref.get();
    final current = snap.data()?['status'] as String?;
    final next = switch (current) {
      'searching_staff' => 'on_the_way',
      'on_the_way' => 'completed',
      _ => current,
    };
    if (next == null || next == current) return;
    if (next == 'completed') {
      final paymentDoc = await _db.collection('payments').doc(bookingId).get();
      if (!paymentDoc.exists) {
        throw StateError('Pembayaran pesanan tidak ditemukan.');
      }
      final payment = paymentDoc.data();
      final paymentStatus = payment?['status'] as String?;
      final paymentSummary =
          (snap.data()?['payment_summary'] as Map<String, dynamic>?);
      if (paymentStatus != 'paid' ||
          paymentSummary?['status'] != 'paid') {
        throw StateError(
          'Pesanan hanya dapat diselesaikan setelah pembayaran lunas.',
        );
      }
    }
    await ref.update({
      'status': next,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  @override
  void confirmCourierCod(String bookingId) {
    unawaited(_confirmCourierCodAsync(bookingId));
  }

  Future<void> _confirmCourierCodAsync(String bookingId) async {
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

  PharmacyOrder _orderFromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
    List<PharmacyItem> items,
  ) {
    final data = doc.data() ?? const <String, dynamic>{};
    final patientSnapshot =
        (data['patient_snapshot'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final addressSnapshot =
        (data['address_snapshot'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final pricing =
        (data['pricing'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
    final paymentSummary =
        (data['payment_summary'] as Map<String, dynamic>?) ??
            const <String, dynamic>{};
    final coords = addressSnapshot['coordinates'] as GeoPoint?;

    return PharmacyOrder(
      bookingId: doc.id,
      bookingNumber: (data['booking_number'] as String?) ?? doc.id,
      patientName: (patientSnapshot['full_name'] as String?) ?? '-',
      patientPhone: (patientSnapshot['phone_number'] as String?) ?? '-',
      fullAddress: (addressSnapshot['full_address'] as String?) ?? '-',
      district: (addressSnapshot['district'] as String?) ?? 'Tambolaka',
      latitude: coords?.latitude ?? -9.4281,
      longitude: coords?.longitude ?? 119.2403,
      distanceFromRsKm:
          ((addressSnapshot['distance_from_rs_km'] as num?) ?? 0).toDouble(),
      patientType: _parsePatientType(data['pharmacy_patient_type'] as String?),
      prescriptionLabel: data['prescription_url'] as String?,
      otcRequestNotes: data['patient_notes'] as String?,
      deliveryFee: ((pricing['delivery_fee'] as num?) ?? 0).toInt(),
      discountAmount: ((pricing['discount_amount'] as num?) ?? 0).toInt(),
      items: items,
      status: _parseOrderStatus(data['status'] as String?),
      paymentMethod: _parsePaymentMethod(paymentSummary['method'] as String?),
      paymentStatus: _parsePaymentStatus(paymentSummary['status'] as String?),
      courierName: data['courier_name'] as String?,
      rejectionReason: data['rejection_reason'] as String?,
    );
  }

  PharmacyPatientType _parsePatientType(String? value) {
    for (final t in PharmacyPatientType.values) {
      if (t.firestoreValue == value) return t;
    }
    return PharmacyPatientType.umum;
  }

  PharmacyOrderStatus _parseOrderStatus(String? value) {
    for (final s in PharmacyOrderStatus.values) {
      if (s.firestoreValue == value) return s;
    }
    return PharmacyOrderStatus.pendingVerification;
  }

  PaymentMethod _parsePaymentMethod(String? value) {
    for (final m in PaymentMethod.values) {
      if (m.firestoreValue == value) return m;
    }
    return PaymentMethod.cod;
  }

  PaymentStatus _parsePaymentStatus(String? value) {
    for (final s in PaymentStatus.values) {
      if (s.firestoreValue == value) return s;
    }
    return PaymentStatus.unpaid;
  }
}
