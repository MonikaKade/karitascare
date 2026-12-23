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
  List<PharmacyOrder> loadInitialOrders() => const [];

  Stream<List<PharmacyOrder>> watchOrders() {
    final uid = _currentUid;
    if (uid == null) return const Stream.empty();
    return _db.collection('users').doc(uid).snapshots().asyncExpand((userDoc) {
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
      final itemsSnap = await doc.reference.collection('pharmacy_items').get();
      final items = itemsSnap.docs
          .map((itemDoc) {
            final d = itemDoc.data();
            final name = d['item_name'];
            final quantity = d['quantity'];
            final unit = d['unit'];
            final rawPrice = d['unit_price'];
            final rawSubtotal = d['subtotal'];
            if (name is! String ||
                name.trim().isEmpty ||
                quantity is! num ||
                !quantity.isFinite ||
                quantity <= 0 ||
                quantity != quantity.toInt() ||
                unit is! String) {
              return null;
            }
            final price = rawPrice == null
                ? 0
                : rawPrice is num &&
                      rawPrice.isFinite &&
                      rawPrice > 0 &&
                      rawPrice == rawPrice.toInt()
                ? rawPrice.toInt()
                : null;
            if (price == null ||
                (rawSubtotal != null &&
                    (rawSubtotal is! num || rawSubtotal != quantity * price))) {
              return null;
            }
            return PharmacyItem(
              itemId: itemDoc.id,
              itemName: name,
              quantity: quantity.toInt(),
              unit: unit,
              unitPrice: price,
            );
          })
          .whereType<PharmacyItem>()
          .toList();
      orders.add(_orderFromDoc(doc, items));
    }
    return orders;
  }

  @override
  Future<PharmacyApprovalProposal?> saveVerifiedBill(
    String bookingId,
    List<PharmacyItem> items,
  ) => _saveVerifiedBillAsync(bookingId, items);

  Future<PharmacyApprovalProposal?> _saveVerifiedBillAsync(
    String bookingId,
    List<PharmacyItem> items,
  ) async {
    final bookingRef = _db.collection('bookings').doc(bookingId);
    final proposalRef = bookingRef.collection('pharmacy_proposals').doc();
    final legacyItemDocs = await bookingRef.collection('pharmacy_items').get();
    final serviceSubtotal = items.fold<int>(
      0,
      (total, item) => total + item.subtotal,
    );
    if (items.isEmpty ||
        items.any(
          (item) =>
              item.itemId.trim().isEmpty ||
              item.itemName.trim().isEmpty ||
              item.quantity <= 0 ||
              item.unitPrice <= 0 ||
              item.unit.trim().isEmpty,
        )) {
      throw const FormatException('Item usulan Farmasi tidak valid.');
    }
    if (items.map((item) => item.itemId).toSet().length != items.length) {
      throw const FormatException('ID item usulan harus unik.');
    }
    final proposedItems = [
      for (final item in items)
        {
          'item_id': item.itemId,
          'item_name': item.itemName,
          'quantity': item.quantity,
          'unit': item.unit,
          'unit_price': item.unitPrice,
          'subtotal': item.subtotal,
        },
    ];
    return _db.runTransaction((transaction) async {
      final bookingSnap = await transaction.get(bookingRef);
      final booking = bookingSnap.data();
      if (booking == null) throw StateError('Pesanan Farmasi tidak ditemukan.');
      final status = booking['status'];
      if (status != 'pending_verification' &&
          status != 'patient_rejected_change') {
        throw StateError(
          'Pesanan tidak dapat menerima usulan pada status $status.',
        );
      }
      final pricing =
          (booking['pricing'] as Map?)?.cast<String, dynamic>() ??
          const <String, dynamic>{};
      final delivery = pricing['delivery_fee'];
      final discount = pricing['discount_amount'];
      if (delivery is! num ||
          delivery < 0 ||
          delivery != delivery.toInt() ||
          discount is! num ||
          discount < 0 ||
          discount != discount.toInt()) {
        throw const FormatException('Pricing awal Farmasi tidak valid.');
      }
      final snapshotValue = booking['pharmacy_items_snapshot'];
      final oldRows = <Map<String, dynamic>>[];
      final itemRefs = <DocumentReference<Map<String, dynamic>>>[];
      if (snapshotValue is List) {
        for (final row in snapshotValue) {
          if (row is! Map || row['item_id'] is! String) {
            throw const FormatException('Snapshot item Farmasi tidak valid.');
          }
          final itemId = row['item_id'] as String;
          itemRefs.add(bookingRef.collection('pharmacy_items').doc(itemId));
          oldRows.add(Map<String, dynamic>.from(row));
        }
      } else {
        for (final doc in legacyItemDocs.docs) {
          itemRefs.add(doc.reference);
        }
      }
      final actualRows = <Map<String, dynamic>>[];
      for (var index = 0; index < itemRefs.length; index++) {
        final itemSnap = await transaction.get(itemRefs[index]);
        final data = itemSnap.data();
        if (data == null)
          throw StateError('Item pesanan berubah. Muat ulang pesanan.');
        actualRows.add({'item_id': itemSnap.id, ...data});
      }
      if (snapshotValue is List) {
        for (var index = 0; index < oldRows.length; index++) {
          final old = oldRows[index];
          final actual = actualRows[index];
          for (final field in const [
            'item_id',
            'item_name',
            'quantity',
            'unit',
            'unit_price',
            'subtotal',
          ]) {
            if (old[field] != actual[field]) {
              throw StateError(
                'Snapshot item berubah. Muat ulang pesanan Farmasi.',
              );
            }
          }
        }
      }
      if (snapshotValue is! List) oldRows.addAll(actualRows);
      final oldPricing = pricing;
      final parsedPrevious = PharmacyApprovalProposal.tryParse({
        'proposal_id': 'validation',
        'proposal_version': 1,
        'previous_items': oldRows,
        'proposed_items': proposedItems,
        'previous_pricing': oldPricing,
        'proposed_pricing': {
          'service_subtotal': serviceSubtotal,
          'delivery_fee': delivery,
          'discount_amount': discount,
          'grand_total': serviceSubtotal + delivery - discount,
        },
      });
      if (parsedPrevious == null) {
        throw const FormatException(
          'Rincian booking lama tidak valid untuk perubahan.',
        );
      }
      final previousTotal = (oldPricing['grand_total'] as num?)?.toInt() ?? 0;
      final itemsChanged =
          oldRows.length != proposedItems.length ||
          items.any(
            (item) => !oldRows.any(
              (row) =>
                  row['item_id'] == item.itemId &&
                  row['item_name'] == item.itemName &&
                  row['quantity'] == item.quantity &&
                  row['unit'] == item.unit &&
                  row['unit_price'] == item.unitPrice &&
                  row['subtotal'] == item.subtotal,
            ),
          );
      final total = serviceSubtotal + delivery - discount;
      if (total < 0)
        throw const FormatException('Total usulan tidak boleh negatif.');
      if (status != 'patient_rejected_change' &&
          !itemsChanged &&
          previousTotal == total) {
        transaction.update(bookingRef, {
          'is_prescription_verified': true,
          'verified_by_uid': _currentUid,
          'status': 'waiting_payment',
          'updated_at': FieldValue.serverTimestamp(),
        });
        return null;
      }
      final previousApproval = _safeMap(booking['pharmacy_approval']);
      final version = PharmacyApprovalProposal.nextVersion(
        previousApproval['proposal_version'],
      );
      final proposal = {
        'proposal_id': proposalRef.id,
        'proposal_version': version,
        'status': 'pending_patient_approval',
        'previous_pricing': oldPricing,
        'previous_items': oldRows,
        'proposed_pricing': {
          'service_subtotal': serviceSubtotal,
          'delivery_fee': delivery,
          'discount_amount': discount,
          'grand_total': total,
          'estimated_total_available': true,
        },
        'proposed_items': proposedItems,
        'created_at': FieldValue.serverTimestamp(),
      };
      final parsedProposal = PharmacyApprovalProposal.tryParse(proposal);
      if (parsedProposal == null) {
        throw const FormatException('Snapshot usulan Farmasi tidak konsisten.');
      }
      transaction.set(proposalRef, proposal);
      transaction.update(bookingRef, {
        'pharmacy_approval': proposal,
        'status': 'pending_patient_approval',
        'updated_at': FieldValue.serverTimestamp(),
      });
      return parsedProposal;
    });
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
  void acceptCourierAssignment(String bookingId) {
    unawaited(_acceptCourierAssignmentAsync(bookingId));
  }

  Future<void> _acceptCourierAssignmentAsync(String bookingId) async {
    await _db.collection('bookings').doc(bookingId).update({
      'status': 'assigned',
      'updated_at': FieldValue.serverTimestamp(),
    });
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
      'searching_staff' || 'assigned' => 'on_the_way',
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
      if (paymentStatus != 'paid' || paymentSummary?['status'] != 'paid') {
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
    final patientSnapshot = _safeMap(data['patient_snapshot']);
    final addressSnapshot = _safeMap(data['address_snapshot']);
    final pricing = _safeMap(data['pricing']);
    final paymentSummary = _safeMap(data['payment_summary']);
    final rawCoords = addressSnapshot['coordinates'];
    final coords = rawCoords is GeoPoint ? rawCoords : null;
    final approval = _safeMap(data['pharmacy_approval']);
    final rawProposedItems = approval['proposed_items'];
    final proposedItems = rawProposedItems is List
        ? rawProposedItems
              .map(_safeProposedItem)
              .whereType<PharmacyItem>()
              .toList()
        : const <PharmacyItem>[];
    final previousPricing = _safeMap(approval['previous_pricing']);
    final proposedPricing = _safeMap(approval['proposed_pricing']);

    return PharmacyOrder(
      bookingId: doc.id,
      bookingNumber: data['booking_number'] is String
          ? data['booking_number'] as String
          : doc.id,
      patientName: patientSnapshot['full_name'] is String
          ? patientSnapshot['full_name'] as String
          : '-',
      patientPhone: patientSnapshot['phone_number'] is String
          ? patientSnapshot['phone_number'] as String
          : '-',
      fullAddress: addressSnapshot['full_address'] is String
          ? addressSnapshot['full_address'] as String
          : '-',
      district: addressSnapshot['district'] is String
          ? addressSnapshot['district'] as String
          : 'Tambolaka',
      latitude: coords?.latitude ?? -9.4281,
      longitude: coords?.longitude ?? 119.2403,
      distanceFromRsKm: ((addressSnapshot['distance_from_rs_km'] as num?) ?? 0)
          .toDouble(),
      patientType: _parsePatientType(
        data['pharmacy_patient_type'] is String
            ? data['pharmacy_patient_type'] as String
            : null,
      ),
      prescriptionLabel: data['prescription_url'] is String
          ? data['prescription_url'] as String
          : null,
      otcRequestNotes: data['patient_notes'] is String
          ? data['patient_notes'] as String
          : null,
      deliveryFee: _safeNonNegativeInt(pricing['delivery_fee']) ?? 0,
      discountAmount: _safeNonNegativeInt(pricing['discount_amount']) ?? 0,
      items: items,
      status: _parseOrderStatus(
        data['status'] is String ? data['status'] as String : null,
      ),
      paymentMethod: _parsePaymentMethod(
        paymentSummary['method'] is String
            ? paymentSummary['method'] as String
            : null,
      ),
      paymentStatus: _parsePaymentStatus(
        paymentSummary['status'] is String
            ? paymentSummary['status'] as String
            : null,
      ),
      courierName: data['courier_name'] is String
          ? data['courier_name'] as String
          : null,
      rejectionReason: data['rejection_reason'] is String
          ? data['rejection_reason'] as String
          : null,
      proposedItems: proposedItems,
      previousGrandTotal: _safeNonNegativeInt(previousPricing['grand_total']),
      proposedGrandTotal: _safeNonNegativeInt(proposedPricing['grand_total']),
      proposalId: approval['proposal_id'] is String
          ? approval['proposal_id'] as String
          : null,
      proposalVersion: _safeNonNegativeInt(approval['proposal_version']),
    );
  }

  Map<String, dynamic> _safeMap(Object? value) {
    if (value is! Map) return const <String, dynamic>{};
    try {
      return Map<String, dynamic>.from(value);
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  int? _safeNonNegativeInt(Object? value) =>
      value is num && value.isFinite && value >= 0 && value == value.toInt()
      ? value.toInt()
      : null;

  PharmacyItem? _safeProposedItem(Object? value) {
    final row = _safeMap(value);
    final id = row['item_id'];
    final name = row['item_name'];
    final quantity = _safeNonNegativeInt(row['quantity']);
    final price = _safeNonNegativeInt(row['unit_price']);
    final subtotal = _safeNonNegativeInt(row['subtotal']);
    final unit = row['unit'];
    if (id is! String ||
        id.isEmpty ||
        name is! String ||
        name.trim().isEmpty ||
        quantity == null ||
        quantity == 0 ||
        price == null ||
        price == 0 ||
        unit is! String ||
        subtotal != quantity * price)
      return null;
    return PharmacyItem(
      itemId: id,
      itemName: name,
      quantity: quantity,
      unit: unit,
      unitPrice: price,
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
