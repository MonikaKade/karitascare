import '../../staff/domain/staff_models.dart';

enum PharmacyPatientType {
  otc('otc', 'Obat & Alkes OTC'),
  prbKronis('prb_kronis', 'Pasien PRB & Kronis'),
  umum('umum', 'Pasien Umum'),
  asuransi('asuransi', 'Pasien Asuransi'),
  perusahaan('perusahaan', 'Pasien Perusahaan');

  const PharmacyPatientType(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

enum PharmacyOrderStatus {
  pendingVerification('pending_verification', 'Perlu Verifikasi'),
  waitingPayment('waiting_payment', 'Menunggu Pembayaran'),
  readyToPack('ready_to_pack', 'Siap Dikemas'),
  searchingCourier('searching_staff', 'Mencari Pengantar RS'),
  onDelivery('on_the_way', 'Dalam Perjalanan'),
  completed('completed', 'Obat Diterima'),
  cancelled('cancelled', 'Ditolak');

  const PharmacyOrderStatus(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

class PharmacyItem {
  const PharmacyItem({
    required this.itemId,
    required this.itemName,
    required this.quantity,
    required this.unit,
    required this.unitPrice,
  });

  final String itemId;
  final String itemName;
  final int quantity;
  final String unit;
  final int unitPrice;

  int get subtotal => quantity * unitPrice;
}

class PharmacyOrder {
  const PharmacyOrder({
    required this.bookingId,
    required this.bookingNumber,
    required this.patientName,
    required this.patientPhone,
    required this.fullAddress,
    required this.district,
    required this.latitude,
    required this.longitude,
    required this.distanceFromRsKm,
    required this.patientType,
    this.prescriptionLabel,
    this.otcRequestNotes,
    required this.deliveryFee,
    this.discountAmount = 0,
    required this.items,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    this.courierName,
    this.rejectionReason,
  });

  final String bookingId;
  final String bookingNumber;
  final String patientName;
  final String patientPhone;
  final String fullAddress;
  final String district;
  final double latitude;
  final double longitude;
  final double distanceFromRsKm;
  final PharmacyPatientType patientType;
  final String? prescriptionLabel;
  final String? otcRequestNotes;
  final int deliveryFee;
  final int discountAmount;
  final List<PharmacyItem> items;
  final PharmacyOrderStatus status;
  final PaymentMethod paymentMethod;
  final PaymentStatus paymentStatus;
  final String? courierName;
  final String? rejectionReason;

  int get serviceSubtotal =>
      items.fold<int>(0, (sum, item) => sum + item.subtotal);

  int get grandTotal {
    final total = serviceSubtotal + deliveryFee - discountAmount;
    return total < 0 ? 0 : total;
  }

  PharmacyOrder copyWith({
    List<PharmacyItem>? items,
    PharmacyOrderStatus? status,
    PaymentStatus? paymentStatus,
    String? courierName,
    String? rejectionReason,
  }) {
    return PharmacyOrder(
      bookingId: bookingId,
      bookingNumber: bookingNumber,
      patientName: patientName,
      patientPhone: patientPhone,
      fullAddress: fullAddress,
      district: district,
      latitude: latitude,
      longitude: longitude,
      distanceFromRsKm: distanceFromRsKm,
      patientType: patientType,
      prescriptionLabel: prescriptionLabel,
      otcRequestNotes: otcRequestNotes,
      deliveryFee: deliveryFee,
      discountAmount: discountAmount,
      items: items ?? this.items,
      status: status ?? this.status,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      courierName: courierName ?? this.courierName,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}
