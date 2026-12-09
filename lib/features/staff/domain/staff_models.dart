import '../../../core/auth/user_role.dart';

enum StaffAvailability {
  available('available', 'Tersedia'),
  busy('busy', 'Sibuk'),
  offline('offline', 'Libur');

  const StaffAvailability(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

enum BookingStatus {
  assigned('assigned', 'Ditugaskan'),
  onTheWay('on_the_way', 'Menuju Lokasi'),
  inProgress('in_progress', 'Sedang Berlangsung'),
  completed('completed', 'Selesai');

  const BookingStatus(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;

  String labelForRole(UserRole role) {
    if (role == UserRole.labAnalyst) {
      switch (this) {
        case BookingStatus.assigned:
          return 'Ditugaskan';
        case BookingStatus.onTheWay:
          return 'Menuju Lokasi';
        case BookingStatus.inProgress:
          return 'Sampel Diambil & Diproses';
        case BookingStatus.completed:
          return 'Hasil Terbit';
      }
    }
    return label;
  }
}

enum PaymentMethod {
  cod('cod', 'Tunai (COD)'),
  qris('qris', 'QRIS');

  const PaymentMethod(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

enum PaymentStatus {
  unpaid('unpaid', 'Belum Lunas'),
  pendingCheck('pending_check', 'Menunggu Verifikasi'),
  paid('paid', 'Lunas');

  const PaymentStatus(this.firestoreValue, this.label);

  final String firestoreValue;
  final String label;
}

class StaffShift {
  const StaffShift({
    required this.shiftId,
    required this.staffRole,
    required this.dayOfWeek,
    required this.startTime,
    required this.endTime,
    this.isActive = true,
  });

  final String shiftId;
  final UserRole staffRole;
  final int dayOfWeek; // 1 (Senin) - 7 (Minggu)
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
}

class VitalSigns {
  const VitalSigns({
    required this.bloodPressure,
    required this.heartRate,
    required this.temperature,
    required this.respiratoryRate,
    required this.spo2,
  });

  final String bloodPressure;
  final String heartRate;
  final String temperature;
  final String respiratoryRate;
  final String spo2;
}

class MedicalRecordEntry {
  const MedicalRecordEntry({
    required this.recordType,
    required this.clinicalNotes,
    required this.recordedAt,
    this.vitalSigns,
    this.attachmentNames = const [],
  });

  final String recordType; // nursing_note | physiotherapy_note | lab_result
  final String clinicalNotes;
  final DateTime recordedAt;
  final VitalSigns? vitalSigns;
  final List<String> attachmentNames;
}

class StaffVisitTask {
  const StaffVisitTask({
    required this.bookingId,
    required this.bookingNumber,
    required this.assignedRole,
    required this.patientName,
    required this.patientPhone,
    this.noRmRs,
    required this.fullAddress,
    required this.district,
    required this.latitude,
    required this.longitude,
    required this.distanceFromRsKm,
    required this.packageName,
    required this.scheduledAt,
    this.patientNotes,
    this.prescriptionLabel,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.grandTotal,
    this.medicalRecord,
  });

  final String bookingId;
  final String bookingNumber;
  final UserRole assignedRole;
  final String patientName;
  final String patientPhone;
  final String? noRmRs;
  final String fullAddress;
  final String district;
  final double latitude;
  final double longitude;
  final double distanceFromRsKm;
  final String packageName;
  final DateTime scheduledAt;
  final String? patientNotes;
  final String? prescriptionLabel;
  final BookingStatus status;
  final PaymentMethod paymentMethod;
  final PaymentStatus paymentStatus;
  final int grandTotal;
  final MedicalRecordEntry? medicalRecord;

  StaffVisitTask copyWith({
    BookingStatus? status,
    PaymentStatus? paymentStatus,
    MedicalRecordEntry? medicalRecord,
  }) {
    return StaffVisitTask(
      bookingId: bookingId,
      bookingNumber: bookingNumber,
      assignedRole: assignedRole,
      patientName: patientName,
      patientPhone: patientPhone,
      noRmRs: noRmRs,
      fullAddress: fullAddress,
      district: district,
      latitude: latitude,
      longitude: longitude,
      distanceFromRsKm: distanceFromRsKm,
      packageName: packageName,
      scheduledAt: scheduledAt,
      patientNotes: patientNotes,
      prescriptionLabel: prescriptionLabel,
      status: status ?? this.status,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus ?? this.paymentStatus,
      grandTotal: grandTotal,
      medicalRecord: medicalRecord ?? this.medicalRecord,
    );
  }
}
