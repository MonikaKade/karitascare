import 'package:flutter/foundation.dart';

import '../../../core/auth/user_role.dart';
import '../domain/staff_models.dart';

/// Holds field staff availability, shifts, and assigned visit tasks.
///
/// TODO(BE-Eva): Replace in-memory mock data with Firestore streams from:
/// - `users/{uid}` (`availability_status`)
/// - `staff_shifts` (`where staff_uid == uid`)
/// - `bookings` (`where assigned_staff_uid == uid`)
/// - `payments` & `medical_records` writes.
class StaffTaskController extends ChangeNotifier {
  StaffTaskController()
    : _availability = StaffAvailability.available,
      _shifts = _initialShifts,
      _tasks = _initialTasks;

  StaffAvailability _availability;
  final List<StaffShift> _shifts;
  final List<StaffVisitTask> _tasks;

  StaffAvailability get availability => _availability;
  List<StaffShift> get shifts => List.unmodifiable(_shifts);

  List<StaffVisitTask> activeTasksFor(UserRole role) => _tasks
      .where(
        (t) => t.assignedRole == role && t.status != BookingStatus.completed,
      )
      .toList();

  List<StaffVisitTask> historyTasksFor(UserRole role) => _tasks
      .where(
        (t) => t.assignedRole == role && t.status == BookingStatus.completed,
      )
      .toList();

  StaffVisitTask? findById(String bookingId) {
    for (final task in _tasks) {
      if (task.bookingId == bookingId) return task;
    }
    return null;
  }

  void setAvailability(StaffAvailability next) {
    if (_availability == next) return;
    _availability = next;
    // TODO(BE-Eva): Update `users/{uid}.availability_status` in Firestore.
    notifyListeners();
  }

  void advanceTaskStatus(String bookingId) {
    final index = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (index == -1) return;

    final current = _tasks[index];
    final nextStatus = switch (current.status) {
      BookingStatus.assigned => BookingStatus.onTheWay,
      BookingStatus.onTheWay => BookingStatus.inProgress,
      BookingStatus.inProgress => BookingStatus.completed,
      BookingStatus.completed => BookingStatus.completed,
    };

    _tasks[index] = current.copyWith(status: nextStatus);
    // TODO(BE-Eva): Update `bookings/{bookingId}.status` & `updated_at` in Firestore.
    notifyListeners();
  }

  void confirmCodPayment(String bookingId) {
    final index = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (index == -1) return;

    _tasks[index] = _tasks[index].copyWith(paymentStatus: PaymentStatus.paid);
    // TODO(BE-Eva): Update `payments/{paymentId}` (`status: 'paid'`, `collected_by_uid`, `paid_at`)
    // and `bookings/{bookingId}.payment_summary.status = 'paid'`.
    notifyListeners();
  }

  void submitMedicalRecord(String bookingId, MedicalRecordEntry record) {
    final index = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (index == -1) return;

    _tasks[index] = _tasks[index].copyWith(medicalRecord: record);
    // TODO(BE-Eva): Upload attachments to Firebase Storage (`/clinical_attachments/` or `/lab_results/`)
    // and create document in `medical_records/{recordId}`.
    notifyListeners();
  }

  static final List<StaffShift> _initialShifts = [
    const StaffShift(
      shiftId: 'shift-1',
      staffRole: UserRole.nurse,
      dayOfWeek: 1,
      startTime: '08:00',
      endTime: '16:00',
    ),
    const StaffShift(
      shiftId: 'shift-2',
      staffRole: UserRole.nurse,
      dayOfWeek: 2,
      startTime: '08:00',
      endTime: '16:00',
    ),
    const StaffShift(
      shiftId: 'shift-3',
      staffRole: UserRole.nurse,
      dayOfWeek: 3,
      startTime: '08:00',
      endTime: '16:00',
    ),
    const StaffShift(
      shiftId: 'shift-4',
      staffRole: UserRole.nurse,
      dayOfWeek: 4,
      startTime: '12:00',
      endTime: '20:00',
    ),
    const StaffShift(
      shiftId: 'shift-5',
      staffRole: UserRole.nurse,
      dayOfWeek: 5,
      startTime: '08:00',
      endTime: '16:00',
    ),
    const StaffShift(
      shiftId: 'shift-6',
      staffRole: UserRole.nurse,
      dayOfWeek: 6,
      startTime: '08:00',
      endTime: '13:00',
      isActive: false,
    ),
  ];

  static final List<StaffVisitTask> _initialTasks = [
    StaffVisitTask(
      bookingId: 'bk-nurse-1',
      bookingNumber: 'KHC-20261209-001',
      assignedRole: UserRole.nurse,
      patientName: 'Ibu Maria Lende',
      patientPhone: '0812-3456-7890',
      noRmRs: 'RM-004192',
      fullAddress: 'Jl. Diponegoro No. 14, Kel. Waitabula',
      district: 'Kota Tambolaka',
      latitude: -9.4292,
      longitude: 119.2254,
      distanceFromRsKm: 2.4,
      packageName: 'Perawatan Luka',
      scheduledAt: DateTime(2026, 12, 9, 13, 30),
      patientNotes: 'Luka pasca operasi bagian kaki kanan, perlu ganti perban.',
      prescriptionLabel: 'Surat Pengantar Dokter (Terverifikasi)',
      status: BookingStatus.assigned,
      paymentMethod: PaymentMethod.cod,
      paymentStatus: PaymentStatus.unpaid,
      grandTotal: 175000,
    ),
    StaffVisitTask(
      bookingId: 'bk-nurse-2',
      bookingNumber: 'KHC-20261208-014',
      assignedRole: UserRole.nurse,
      patientName: 'Bapak Yohanes Bora',
      patientPhone: '0813-9876-5432',
      noRmRs: 'RM-003810',
      fullAddress: 'Jl. Ahmad Yani No. 7, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4310,
      longitude: 119.2291,
      distanceFromRsKm: 3.1,
      packageName: 'Pasang & Lepas Kateter',
      scheduledAt: DateTime(2026, 12, 8, 10, 0),
      patientNotes: 'Penggantian kateter rutin bulanan.',
      prescriptionLabel: 'Resep Tindakan Invasif (Terverifikasi)',
      status: BookingStatus.completed,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
      grandTotal: 220000,
      medicalRecord: MedicalRecordEntry(
        recordType: 'nursing_note',
        clinicalNotes: 'Kateter terpasang baik, tidak ada keluhan nyeri.',
        recordedAt: DateTime(2026, 12, 8, 11, 15),
        vitalSigns: const VitalSigns(
          bloodPressure: '125/80',
          heartRate: '78',
          temperature: '36.6',
          respiratoryRate: '18',
          spo2: '98',
        ),
        attachmentNames: const ['foto_tindakan_003810.jpg'],
      ),
    ),
    StaffVisitTask(
      bookingId: 'bk-physio-1',
      bookingNumber: 'KHC-20261209-003',
      assignedRole: UserRole.physiotherapist,
      patientName: 'Bapak Lukas Kaka',
      patientPhone: '0852-1122-3344',
      noRmRs: 'RM-002914',
      fullAddress: 'Jl. Soekarno-Hatta No. 22, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4265,
      longitude: 119.2315,
      distanceFromRsKm: 3.8,
      packageName: 'Rehabilitasi Pasca Stroke',
      scheduledAt: DateTime(2026, 12, 9, 15, 0),
      patientNotes: 'Latihan gerak ekstremitas kiri minggu ke-3.',
      prescriptionLabel: 'Surat Rujukan Fisioterapi (Terverifikasi)',
      status: BookingStatus.assigned,
      paymentMethod: PaymentMethod.cod,
      paymentStatus: PaymentStatus.unpaid,
      grandTotal: 250000,
    ),
    StaffVisitTask(
      bookingId: 'bk-lab-1',
      bookingNumber: 'KHC-20261209-005',
      assignedRole: UserRole.labAnalyst,
      patientName: 'Ibu Kristina Dairo',
      patientPhone: '0821-4455-6677',
      noRmRs: 'RM-005102',
      fullAddress: 'Jl. Bulgur No. 19, Tambolaka',
      district: 'Kota Tambolaka',
      latitude: -9.4279,
      longitude: 119.2221,
      distanceFromRsKm: 1.2,
      packageName: 'Pengambilan Sampel Lab di Rumah',
      scheduledAt: DateTime(2026, 12, 9, 8, 30),
      patientNotes: 'Cek darah lengkap & gula darah puasa.',
      prescriptionLabel: 'Formulir Permintaan Lab (Terverifikasi)',
      status: BookingStatus.assigned,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
      grandTotal: 190000,
    ),
  ];
}
