import '../../../core/auth/user_role.dart';
import '../../staff/domain/staff_models.dart';

class AdminServicePackage {
  const AdminServicePackage({
    required this.packageId,
    required this.categoryId,
    required this.categoryName,
    required this.simrsServiceCode,
    required this.packageName,
    required this.description,
    required this.basePrice,
    required this.requiresPrescription,
    this.isActive = true,
  });

  final String packageId;
  final String categoryId;
  final String categoryName;
  final String simrsServiceCode;
  final String packageName;
  final String description;
  final int basePrice;
  final bool requiresPrescription;
  final bool isActive;

  AdminServicePackage copyWith({
    String? packageName,
    String? simrsServiceCode,
    int? basePrice,
    bool? requiresPrescription,
    bool? isActive,
  }) {
    return AdminServicePackage(
      packageId: packageId,
      categoryId: categoryId,
      categoryName: categoryName,
      simrsServiceCode: simrsServiceCode ?? this.simrsServiceCode,
      packageName: packageName ?? this.packageName,
      description: description,
      basePrice: basePrice ?? this.basePrice,
      requiresPrescription: requiresPrescription ?? this.requiresPrescription,
      isActive: isActive ?? this.isActive,
    );
  }
}

class AdminSystemSettings {
  const AdminSystemSettings({
    required this.hospitalName,
    required this.hospitalAddress,
    required this.latitude,
    required this.longitude,
    required this.maxServiceRadiusKm,
    required this.pharmacyRatePerKm,
    required this.emergencyPhone,
    required this.infoPhone,
    required this.hospitalQrisImageUrl,
  });

  final String hospitalName;
  final String hospitalAddress;
  final double latitude;
  final double longitude;
  final double maxServiceRadiusKm;
  final int pharmacyRatePerKm;
  final String emergencyPhone;
  final String infoPhone;
  final String hospitalQrisImageUrl;

  AdminSystemSettings copyWith({
    double? latitude,
    double? longitude,
    double? maxServiceRadiusKm,
    int? pharmacyRatePerKm,
    String? emergencyPhone,
    String? infoPhone,
    String? hospitalQrisImageUrl,
  }) {
    return AdminSystemSettings(
      hospitalName: hospitalName,
      hospitalAddress: hospitalAddress,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      maxServiceRadiusKm: maxServiceRadiusKm ?? this.maxServiceRadiusKm,
      pharmacyRatePerKm: pharmacyRatePerKm ?? this.pharmacyRatePerKm,
      emergencyPhone: emergencyPhone ?? this.emergencyPhone,
      infoPhone: infoPhone ?? this.infoPhone,
      hospitalQrisImageUrl: hospitalQrisImageUrl ?? this.hospitalQrisImageUrl,
    );
  }
}

class AdminPromo {
  const AdminPromo({
    required this.promoId,
    required this.code,
    required this.title,
    required this.discountType,
    required this.discountValue,
    required this.minTransaction,
    required this.quota,
    required this.usedCount,
    this.maxDiscountAmount,
    this.applicableCategories = const ['all'],
    this.validFrom,
    this.validUntil,
    this.isActive = true,
  });

  final String promoId;
  final String code;
  final String title;
  final String discountType; // 'percentage' | 'fixed_amount'
  final int discountValue;
  final int minTransaction;
  final int quota;
  final int usedCount;
  final int? maxDiscountAmount;
  final List<String> applicableCategories;
  final DateTime? validFrom;
  final DateTime? validUntil;
  final bool isActive;

  AdminPromo copyWith({
    String? code,
    String? title,
    int? discountValue,
    int? quota,
    int? maxDiscountAmount,
    List<String>? applicableCategories,
    DateTime? validFrom,
    DateTime? validUntil,
    bool? isActive,
  }) {
    return AdminPromo(
      promoId: promoId,
      code: code ?? this.code,
      title: title ?? this.title,
      discountType: discountType,
      discountValue: discountValue ?? this.discountValue,
      minTransaction: minTransaction,
      quota: quota ?? this.quota,
      usedCount: usedCount,
      maxDiscountAmount: maxDiscountAmount ?? this.maxDiscountAmount,
      applicableCategories: applicableCategories ?? this.applicableCategories,
      validFrom: validFrom ?? this.validFrom,
      validUntil: validUntil ?? this.validUntil,
      isActive: isActive ?? this.isActive,
    );
  }
}

class AdminStaffShift {
  const AdminStaffShift({
    required this.shiftId,
    required this.staffUid,
    required this.staffName,
    required this.staffRole,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.isActive = true,
  });

  final String shiftId;
  final String staffUid;
  final String staffName;
  final UserRole staffRole;
  final int dayOfWeek;
  final String startTime;
  final String endTime;
  final bool isActive;

  String get dayName {
    const days = [
      'Senin',
      'Selasa',
      'Rabu',
      'Kamis',
      'Jumat',
      'Sabtu',
      'Minggu',
    ];
    return days[(dayOfWeek - 1).clamp(0, 6)];
  }

  AdminStaffShift copyWith({bool? isActive}) {
    return AdminStaffShift(
      shiftId: shiftId,
      staffUid: staffUid,
      staffName: staffName,
      staffRole: staffRole,
      dayOfWeek: dayOfWeek,
      startTime: startTime,
      endTime: endTime,
      isActive: isActive ?? this.isActive,
    );
  }
}

enum AdminOrderStatus {
  pendingVerification('pending_verification', 'Perlu Verifikasi'),
  waitingPayment('waiting_payment', 'Menunggu Pembayaran'),
  searchingStaff('searching_staff', 'Mencari Petugas'),
  assigned('assigned', 'Ditugaskan'),
  inProgress('in_progress', 'Berlangsung'),
  completed('completed', 'Selesai'),
  cancelled('cancelled', 'Dibatalkan');

  const AdminOrderStatus(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

class AdminOrder {
  const AdminOrder({
    required this.bookingId,
    required this.bookingNumber,
    required this.patientName,
    this.noRmRs,
    required this.categoryId,
    required this.categoryName,
    required this.packageName,
    required this.simrsServiceCode,
    required this.scheduledAt,
    required this.status,
    this.prescriptionLabel,
    required this.isPrescriptionVerified,
    required this.paymentMethod,
    required this.paymentStatus,
    this.qrisProofLabel,
    this.assignedStaffName,
    required this.grandTotal,
    this.clinicalSummary,
    this.icdNotes,
    this.vitalSigns,
    this.isExportedToSimrs = false,
  });

  final String bookingId;
  final String bookingNumber;
  final String patientName;
  final String? noRmRs;
  final String categoryId;
  final String categoryName;
  final String packageName;
  final String simrsServiceCode;
  final DateTime scheduledAt;
  final AdminOrderStatus status;
  final String? prescriptionLabel;
  final bool isPrescriptionVerified;
  final PaymentMethod paymentMethod;
  final PaymentStatus paymentStatus;
  final String? qrisProofLabel;
  final String? assignedStaffName;
  final int grandTotal;
  final String? clinicalSummary;
  final String? icdNotes;
  final Map<String, dynamic>? vitalSigns;
  final bool isExportedToSimrs;

  AdminOrder copyWith({
    AdminOrderStatus? status,
    bool? isPrescriptionVerified,
    PaymentStatus? paymentStatus,
    String? assignedStaffName,
    bool? isExportedToSimrs,
    String? icdNotes,
    Map<String, dynamic>? vitalSigns,
  }) {
    return AdminOrder(
      bookingId: bookingId,
      bookingNumber: bookingNumber,
      patientName: patientName,
      noRmRs: noRmRs,
      categoryId: categoryId,
      categoryName: categoryName,
      packageName: packageName,
      simrsServiceCode: simrsServiceCode,
      scheduledAt: scheduledAt,
      status: status ?? this.status,
      prescriptionLabel: prescriptionLabel,
      isPrescriptionVerified:
          isPrescriptionVerified ?? this.isPrescriptionVerified,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      qrisProofLabel: qrisProofLabel,
      assignedStaffName: assignedStaffName ?? this.assignedStaffName,
      grandTotal: grandTotal,
      clinicalSummary: clinicalSummary,
      icdNotes: icdNotes ?? this.icdNotes,
      vitalSigns: vitalSigns ?? this.vitalSigns,
      isExportedToSimrs: isExportedToSimrs ?? this.isExportedToSimrs,
    );
  }
}

/// Active internal staff account loaded from Firestore `users`.
class AdminStaffMember {
  const AdminStaffMember({
    required this.uid,
    required this.fullName,
    required this.role,
  });

  final String uid;
  final String fullName;
  final UserRole role;
}
