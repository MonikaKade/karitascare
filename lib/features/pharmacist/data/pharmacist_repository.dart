import 'package:flutter/foundation.dart';

import '../../staff/domain/staff_models.dart';
import '../domain/pharmacy_models.dart';

/// Repository contract so Backend (BE Eva) can swap [MockPharmacistRepository]
/// with a Firestore implementation without changing UI widgets.
abstract class PharmacistRepository {
  List<PharmacyOrder> loadInitialOrders();
  void saveVerifiedBill(String bookingId, List<PharmacyItem> items);
  void rejectOrder(String bookingId, String reason);
  void triggerCourierAutoMatch(String bookingId);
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
  void saveVerifiedBill(String bookingId, List<PharmacyItem> items) {
    // TODO(BE-Eva): Write `bookings/{bookingId}/pharmacy_items` and update
    // `pricing.service_subtotal`, `pricing.grand_total`, `is_prescription_verified = true`,
    // `status = 'waiting_payment'`.
  }

  @override
  void rejectOrder(String bookingId, String reason) {
    // TODO(BE-Eva): Update `bookings/{bookingId}.status = 'cancelled'` and notify patient via FCM.
  }

  @override
  void triggerCourierAutoMatch(String bookingId) {
    // TODO(BE-Eva): Call Cloud Function `autoAssignCourier` to assign available RS courier.
  }

  @override
  void advanceCourierStatus(String bookingId) {
    // TODO(BE-Eva): Update `bookings/{bookingId}.status` ('on_the_way' -> 'completed').
  }

  @override
  void confirmCourierCod(String bookingId) {
    // TODO(BE-Eva): Update `payments/{paymentId}.status = 'paid'` & `collected_by_uid`.
  }
}

/// Shared state controller for Pharmacist and RS Courier delivery workflows.
class PharmacistController extends ChangeNotifier {
  PharmacistController({PharmacistRepository? repository})
    : _repository = repository ?? MockPharmacistRepository() {
    _orders = _repository.loadInitialOrders();
  }

  final PharmacistRepository _repository;
  late final List<PharmacyOrder> _orders;

  List<PharmacyOrder> get allOrders => List.unmodifiable(_orders);

  List<PharmacyOrder> get readyToShipOrders => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.readyToPack ||
            o.status == PharmacyOrderStatus.searchingCourier ||
            o.status == PharmacyOrderStatus.onDelivery,
      )
      .toList();

  List<PharmacyOrder> get historyOrders => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.completed ||
            o.status == PharmacyOrderStatus.cancelled,
      )
      .toList();

  List<PharmacyOrder> get activeCourierDeliveries => _orders
      .where(
        (o) =>
            o.status == PharmacyOrderStatus.searchingCourier ||
            o.status == PharmacyOrderStatus.onDelivery,
      )
      .toList();

  List<PharmacyOrder> get completedCourierDeliveries => _orders
      .where((o) => o.status == PharmacyOrderStatus.completed)
      .toList();

  PharmacyOrder? findById(String bookingId) {
    for (final order in _orders) {
      if (order.bookingId == bookingId) return order;
    }
    return null;
  }

  void verifyAndSendBill(String bookingId, List<PharmacyItem> items) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    _repository.saveVerifiedBill(bookingId, items);
    _orders[index] = _orders[index].copyWith(
      items: List<PharmacyItem>.from(items),
      status: PharmacyOrderStatus.waitingPayment,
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

  void advanceCourierStatus(String bookingId) {
    final index = _orders.indexWhere((o) => o.bookingId == bookingId);
    if (index == -1) return;

    final current = _orders[index];
    final nextStatus = switch (current.status) {
      PharmacyOrderStatus.searchingCourier => PharmacyOrderStatus.onDelivery,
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
    _orders[index] = _orders[index].copyWith(
      paymentStatus: PaymentStatus.paid,
    );
    notifyListeners();
  }
}
