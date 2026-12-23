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
  pendingPatientApproval(
    'pending_patient_approval',
    'Menunggu Persetujuan Pasien',
  ),
  patientRejectedChange('patient_rejected_change', 'Perubahan Ditolak Pasien'),
  waitingPayment('waiting_payment', 'Menunggu Pembayaran'),
  readyToPack('ready_to_pack', 'Siap Dikemas'),
  searchingCourier('searching_staff', 'Mencari Pengantar RS'),
  assigned('assigned', 'Kurir Ditugaskan'),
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

class PharmacyApprovalProposal {
  const PharmacyApprovalProposal({
    required this.id,
    required this.version,
    required this.previousItems,
    required this.proposedItems,
    required this.previousPricing,
    required this.proposedPricing,
  });

  final String id;
  final int version;
  final List<PharmacyItem> previousItems, proposedItems;
  final Map<String, dynamic> previousPricing, proposedPricing;

  int get previousTotal => (previousPricing['grand_total'] as num).toInt();
  int get proposedTotal => (proposedPricing['grand_total'] as num).toInt();

  static bool isCurrentPending(
    Object? raw,
    String expectedId,
    int expectedVersion,
  ) =>
      raw is Map &&
      raw['status'] == 'pending_patient_approval' &&
      raw['proposal_id'] == expectedId &&
      raw['proposal_version'] == expectedVersion;

  static int nextVersion(Object? current) =>
      (current is num && current >= 0 && current == current.toInt()
          ? current.toInt()
          : 0) +
      1;

  static PharmacyApprovalProposal? tryParse(Object? value) {
    if (value is! Map) return null;
    try {
      final id = value['proposal_id'];
      final version = value['proposal_version'];
      final oldRows = value['previous_items'];
      final nextRows = value['proposed_items'];
      final oldPricing = value['previous_pricing'];
      final nextPricing = value['proposed_pricing'];
      if (id is! String ||
          id.isEmpty ||
          version is! int ||
          version < 1 ||
          oldRows is! List ||
          nextRows is! List ||
          nextRows.isEmpty ||
          oldPricing is! Map ||
          nextPricing is! Map)
        return null;
      List<PharmacyItem>? items(List rows, {required bool allowUnpriced}) {
        final result = <PharmacyItem>[];
        for (final row in rows) {
          if (row is! Map) return null;
          final itemId = row['item_id'];
          final name = row['item_name'];
          final quantity = row['quantity'];
          final unit = row['unit'];
          final price = row['unit_price'];
          final lineSubtotal = row['subtotal'];
          if (itemId is! String ||
              itemId.isEmpty ||
              name is! String ||
              name.trim().isEmpty ||
              quantity is! num ||
              quantity <= 0 ||
              quantity != quantity.toInt() ||
              unit is! String) {
            return null;
          }
          if (price == null && allowUnpriced && lineSubtotal == null) {
            result.add(
              PharmacyItem(
                itemId: itemId,
                itemName: name,
                quantity: quantity.toInt(),
                unit: unit,
                unitPrice: 0,
              ),
            );
            continue;
          }
          if (price is! num ||
              price <= 0 ||
              price != price.toInt() ||
              lineSubtotal is! num ||
              lineSubtotal != quantity * price) {
            return null;
          }
          result.add(
            PharmacyItem(
              itemId: itemId,
              itemName: name,
              quantity: quantity.toInt(),
              unit: unit,
              unitPrice: price.toInt(),
            ),
          );
        }
        return result;
      }

      final previousItems = items(oldRows, allowUnpriced: true);
      final proposedItems = items(nextRows, allowUnpriced: false);
      if (previousItems == null || proposedItems == null) return null;
      if (proposedItems.map((item) => item.itemId).toSet().length !=
          proposedItems.length)
        return null;
      final previousPricing = Map<String, dynamic>.from(oldPricing);
      final proposedPricing = Map<String, dynamic>.from(nextPricing);
      bool validPricing(
        Map<String, dynamic> pricing,
        List<PharmacyItem> lines,
      ) {
        final subtotal = pricing['service_subtotal'];
        final delivery = pricing['delivery_fee'];
        final discount = pricing['discount_amount'];
        final total = pricing['grand_total'];
        if (subtotal is! num ||
            delivery is! num ||
            discount is! num ||
            total is! num ||
            subtotal < 0 ||
            delivery < 0 ||
            discount < 0 ||
            total < 0 ||
            subtotal != subtotal.toInt() ||
            delivery != delivery.toInt() ||
            discount != discount.toInt() ||
            total != total.toInt() ||
            (pricing['estimated_total_available'] != false &&
                subtotal !=
                    lines.fold<int>(0, (sum, item) => sum + item.subtotal)) ||
            total != subtotal + delivery - discount) {
          return false;
        }
        return true;
      }

      if (!validPricing(previousPricing, previousItems) ||
          !validPricing(proposedPricing, proposedItems))
        return null;
      return PharmacyApprovalProposal(
        id: id,
        version: version,
        previousItems: previousItems,
        proposedItems: proposedItems,
        previousPricing: previousPricing,
        proposedPricing: proposedPricing,
      );
    } catch (_) {
      return null;
    }
  }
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
    this.proposedItems = const [],
    this.previousGrandTotal,
    this.proposedGrandTotal,
    this.proposalId,
    this.proposalVersion,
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
  final List<PharmacyItem> proposedItems;
  final int? previousGrandTotal, proposedGrandTotal;
  final String? proposalId;
  final int? proposalVersion;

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
    List<PharmacyItem>? proposedItems,
    int? previousGrandTotal,
    int? proposedGrandTotal,
    String? proposalId,
    int? proposalVersion,
    bool clearProposal = false,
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
      proposedItems: clearProposal
          ? const []
          : proposedItems ?? this.proposedItems,
      previousGrandTotal: clearProposal
          ? null
          : previousGrandTotal ?? this.previousGrandTotal,
      proposedGrandTotal: clearProposal
          ? null
          : proposedGrandTotal ?? this.proposedGrandTotal,
      proposalId: clearProposal ? null : proposalId ?? this.proposalId,
      proposalVersion: clearProposal
          ? null
          : proposalVersion ?? this.proposalVersion,
    );
  }
}
