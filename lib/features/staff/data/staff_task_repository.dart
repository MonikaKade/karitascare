import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../../core/auth/user_role.dart';
import '../domain/staff_models.dart';
import 'firestore_staff_task_repository.dart';

/// Holds field staff availability, shifts, and assigned visit tasks.
class StaffTaskController extends ChangeNotifier {
  StaffTaskController({FirestoreStaffTaskRepository? firestoreRepository})
    : _firestoreRepo = firestoreRepository,
      _availability = StaffAvailability.available,
      _shifts = firestoreRepository == null ? _initialShifts : <StaffShift>[],
      _tasks = firestoreRepository == null ? _initialTasks : <StaffVisitTask>[] {
    final repo = _firestoreRepo;
    if (repo != null) {
      _authSubscription = FirebaseAuth.instance.authStateChanges().listen((
        user,
      ) async {
        for (final sub in _subscriptions) {
          await sub.cancel();
        }
        _subscriptions.clear();
        _shifts.clear();
        _tasks.clear();
        _availability = StaffAvailability.available;
        notifyListeners();
        if (user == null) return;
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final data = userDoc.data();
        final role = UserRole.fromString(data?['role'] as String?);
        if (userDoc.exists &&
            data?['is_active'] == true &&
            role != null &&
            role.isFieldStaff) {
          _subscribeToStaffStreams(repo);
        }
      });
    }
  }

  final FirestoreStaffTaskRepository? _firestoreRepo;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  StreamSubscription<dynamic>? _authSubscription;
  StaffAvailability _availability;
  final List<StaffShift> _shifts;
  final List<StaffVisitTask> _tasks;

  void _subscribeToStaffStreams(FirestoreStaffTaskRepository repo) {
    _subscriptions.addAll([
      repo.watchAvailability().listen((next) {
        _availability = next;
        notifyListeners();
      }),
      repo.watchMyShifts().listen((items) {
        _shifts
          ..clear()
          ..addAll(items);
        notifyListeners();
      }),
      repo.watchAssignedTasks().listen((items) {
        _tasks
          ..clear()
          ..addAll(items);
        notifyListeners();
      }),
    ]);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }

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
    _firestoreRepo?.setAvailability(next);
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
    _firestoreRepo?.updateTaskStatus(bookingId, nextStatus);
    notifyListeners();
  }

  void confirmCodPayment(String bookingId) {
    final index = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (index == -1) return;

    _tasks[index] = _tasks[index].copyWith(paymentStatus: PaymentStatus.paid);
    _firestoreRepo?.confirmCodPayment(bookingId);
    notifyListeners();
  }

  Future<void> submitMedicalRecord(
    String bookingId,
    MedicalRecordEntry record,
  ) async {
    final index = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (index == -1) return;

    await _firestoreRepo?.submitMedicalRecord(bookingId, record);
    final currentIndex = _tasks.indexWhere((t) => t.bookingId == bookingId);
    if (currentIndex == -1) return;

    _tasks[currentIndex] = _tasks[currentIndex].copyWith(medicalRecord: record);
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
