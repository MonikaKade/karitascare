import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../staff/domain/staff_models.dart';
import '../domain/pharmacy_models.dart';
import 'firestore_pharmacist_repository.dart';

/// Repository contract so Backend (BE Eva) can swap [MockPharmacistRepository]
/// with a Firestore implementation without changing UI widgets.
abstract class PharmacistRepository {
  List<PharmacyOrder> loadInitialOrders();
  Future<PharmacyApprovalProposal?> saveVerifiedBill(
    String bookingId,
    List<PharmacyItem> items,
  );
  void rejectOrder(String bookingId, String reason);
  void triggerCourierAutoMatch(String bookingId);
  void acceptCourierAssignment(String bookingId);
  void advanceCourierStatus(String bookingId);
  void confirmCourierCod(String bookingId);
}

class MockPharmacistRepository implements PharmacistRepository {
  @override
  List<PharmacyOrder> loadInitialOrders() => [
    const PharmacyOrder(
      bookingId: 'bk-farm-1',
      bookingNumber: 'KHC-20261209-101',
      patientName: 'Ibu Agnes Moto',
      patientPhone: '0812-7788-9900',
      fullAddress: 'Jl. Pemuda No. 8, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4301,
      longitude: 119.2280,
      distanceFromRsKm: 3.2,
      patientType: PharmacyPatientType.prbKronis,
      prescriptionLabel: 'Foto Resep Dokter Umum (Menunggu Verifikasi)',
      deliveryFee: 12000, // ceil(3.2) = 4 km * 3000
      items: [],
      status: PharmacyOrderStatus.pendingVerification,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.unpaid,
    ),
    const PharmacyOrder(
      bookingId: 'bk-farm-2',
      bookingNumber: 'KHC-20261209-102',
      patientName: 'Bapak Daniel Ngongo',
      patientPhone: '0813-5544-3322',
      fullAddress: 'Jl. Jenderal Sudirman No. 31, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4255,
      longitude: 119.2210,
      distanceFromRsKm: 2.0,
      patientType: PharmacyPatientType.otc,
      otcRequestNotes: 'Paracetamol 500mg (2 strip), Vitamin C 500mg (1 botol)',
      deliveryFee: 6000,
      items: [
        PharmacyItem(
          itemId: 'item-1',
          itemName: 'Paracetamol 500mg',
          quantity: 2,
          unit: 'Strip',
          unitPrice: 10000,
        ),
        PharmacyItem(
          itemId: 'item-2',
          itemName: 'Vitamin C 500mg',
          quantity: 1,
          unit: 'Botol',
          unitPrice: 35000,
        ),
      ],
      status: PharmacyOrderStatus.readyToPack,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
    ),
    const PharmacyOrder(
      bookingId: 'bk-farm-3',
      bookingNumber: 'KHC-20261209-103',
      patientName: 'Ibu Martha Bili',
      patientPhone: '0821-8899-0011',
      fullAddress: 'Jl. Bulgur No. 45, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4282,
      longitude: 119.2244,
      distanceFromRsKm: 1.5,
      patientType: PharmacyPatientType.umum,
      prescriptionLabel: 'Resep Obat Rawat Jalan (Terverifikasi)',
      deliveryFee: 6000,
      items: [
        PharmacyItem(
          itemId: 'item-3',
          itemName: 'Amoxicillin 500mg',
          quantity: 1,
          unit: 'Strip',
          unitPrice: 18000,
        ),
      ],
      status: PharmacyOrderStatus.searchingCourier,
      paymentMethod: PaymentMethod.cod,
      paymentStatus: PaymentStatus.unpaid,
      courierName: 'Kurir RS (Demo)',
    ),
    const PharmacyOrder(
      bookingId: 'bk-farm-4',
      bookingNumber: 'KHC-20261208-095',
      patientName: 'Bapak Petrus Lalo',
      patientPhone: '0852-6677-8899',
      fullAddress: 'Jl. El Tari No. 3, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4330,
      longitude: 119.2305,
      distanceFromRsKm: 4.1,
      patientType: PharmacyPatientType.asuransi,
      prescriptionLabel: 'Resep Asuransi (Terverifikasi)',
      deliveryFee: 15000,
      items: [
        PharmacyItem(
          itemId: 'item-4',
          itemName: 'Amlodipine 5mg',
          quantity: 3,
          unit: 'Strip',
          unitPrice: 15000,
        ),
      ],
      status: PharmacyOrderStatus.completed,
      paymentMethod: PaymentMethod.cod,
      paymentStatus: PaymentStatus.paid,
      courierName: 'Kurir RS (Demo)',
    ),
  ];

  @override
  Future<PharmacyApprovalProposal?> saveVerifiedBill(
    String bookingId,
    List<PharmacyItem> items,
  ) async => null;

  @override
  void rejectOrder(String bookingId, String reason) {}

  @override
  void triggerCourierAutoMatch(String bookingId) {}

  @override
  void acceptCourierAssignment(String bookingId) {}

  @override
  void advanceCourierStatus(String bookingId) {}

  @override
  void confirmCourierCod(String bookingId) {}
}

/// Shared state controller for Pharmacist and RS Courier delivery workflows.
class PharmacistController extends ChangeNotifier {
  PharmacistController({PharmacistRepository? repository})
    : _repository = repository ?? MockPharmacistRepository() {
    _orders = List<PharmacyOrder>.from(_repository.loadInitialOrders());
    final repo = _repository;
    if (repo is FirestorePharmacistRepository) {
      _authSub = FirebaseAuth.instance.authStateChanges().listen((user) async {
        await _ordersSub?.cancel();
        _ordersSub = null;
        if (user == null) return;
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final data = userDoc.data();
        if (!userDoc.exists ||
            data?['is_active'] != true ||
            (data?['role'] != 'pharmacist' && data?['role'] != 'courier')) {
          return;
        }
        _ordersSub = repo.watchOrders().listen((items) {
          _orders
            ..clear()
            ..addAll(items);
          notifyListeners();
        });
      });
    }
  }

  final PharmacistRepository _repository;
  StreamSubscription<List<PharmacyOrder>>? _ordersSub;
  StreamSubscription<dynamic>? _authSub;
  late final List<PharmacyOrder> _orders;

  @override
  void dispose() {
    _authSub?.cancel();
    _ordersSub?.cancel();
    super.dispose();
  }

  List<PharmacyOrder> get allOrders => List.unmodifiable(_orders);

  List<PharmacyOrder> get readyToShipOrders => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.readyToPack ||
            o.status == PharmacyOrderStatus.searchingCourier ||
            o.status == PharmacyOrderStatus.assigned ||
            o.status == PharmacyOrderStatus.onDelivery,
      )
      .toList();

  List<PharmacyOrder> get historyOrders => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.completed ||
            o.status == PharmacyOrderStatus.cancelled ||
            o.status == PharmacyOrderStatus.patientRejectedChange,
      )
      .toList();

  List<PharmacyOrder> get activeCourierDeliveries => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.searchingCourier ||
            o.status == PharmacyOrderStatus.assigned ||
            o.status == PharmacyOrderStatus.onDelivery,
      )
      .toList();

  List<PharmacyOrder> get completedCourierDeliveries =>
      _orders.where((o) => o.status == PharmacyOrderStatus.completed).toList();

  PharmacyOrder? findById(String bookingId) {
    for (final order in _orders) {
      if (order.bookingId == bookingId) return order;
    }
    return null;
  }

  Future<void> verifyAndSendBill(
    String bookingId,
    List<PharmacyItem> items,
  ) async {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    final proposal = await _repository.saveVerifiedBill(
      bookingId,
      items,
    );
    _orders[index] = _orders[index].copyWith(
      items: List<PharmacyItem>.from(items),
      status: proposal != null
          ? PharmacyOrderStatus.pendingPatientApproval
          : PharmacyOrderStatus.waitingPayment,
      proposedItems: proposal?.proposedItems ?? const [],
      previousGrandTotal: proposal?.previousTotal,
      proposedGrandTotal: proposal?.proposedTotal,
      proposalId: proposal?.id,
      proposalVersion: proposal?.version,
      clearProposal: proposal == null,
    );
    notifyListeners();
  }

  void rejectOrder(String bookingId, String reason) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    _repository.rejectOrder(bookingId, reason);
    _orders[index] = _orders[index].copyWith(
      status: PharmacyOrderStatus.cancelled,
      rejectionReason: reason,
    );
    notifyListeners();
  }

  void markReadyAndFindCourier(String bookingId) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    _repository.triggerCourierAutoMatch(bookingId);
    _orders[index] = _orders[index].copyWith(
      status: PharmacyOrderStatus.searchingCourier,
      courierName: 'Kurir RS (Auto-Assigned)',
    );
    notifyListeners();
  }

  void acceptCourierAssignment(String bookingId) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    _repository.acceptCourierAssignment(bookingId);
    _orders[index] = _orders[index].copyWith(
      status: PharmacyOrderStatus.assigned,
    );
    notifyListeners();
  }

  void advanceCourierStatus(String bookingId) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    final current = _orders[index];
    final nextStatus = switch (current.status) {
      PharmacyOrderStatus.searchingCourier ||
      PharmacyOrderStatus.assigned => PharmacyOrderStatus.onDelivery,
      PharmacyOrderStatus.onDelivery => PharmacyOrderStatus.completed,
      _ => current.status,
    };

    _repository.advanceCourierStatus(bookingId);
    _orders[index] = current.copyWith(status: nextStatus);
    notifyListeners();
  }

  void confirmCourierCod(String bookingId) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    _repository.confirmCourierCod(bookingId);
    _orders[index] = _orders[index].copyWith(paymentStatus: PaymentStatus.paid);
    notifyListeners();
  }
}
