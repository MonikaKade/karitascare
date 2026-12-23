import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/auth/user_role.dart';
import '../../../core/storage/supabase_storage_service.dart';
import '../domain/staff_models.dart';

/// Firestore & Supabase Storage backend for field staff operations.
class FirestoreStaffTaskRepository {
  FirestoreStaffTaskRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  String? get _currentUid => _auth.currentUser?.uid;

  Stream<StaffAvailability> watchAvailability() {
    final uid = _currentUid;
    if (uid == null) return const Stream.empty();
    return _db.collection('users').doc(uid).snapshots().map((doc) {
      final raw = doc.data()?['availability_status'] as String?;
      for (final item in StaffAvailability.values) {
        if (item.firestoreValue == raw) return item;
      }
      return StaffAvailability.available;
    });
  }

  Stream<List<StaffShift>> watchMyShifts() {
    final uid = _currentUid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('staff_shifts')
        .where('staff_uid', isEqualTo: uid)
        .snapshots()
        .map(
          (snap) => snap.docs.map((doc) {
            final d = doc.data();
            return StaffShift(
              shiftId: doc.id,
              staffRole:
                  UserRole.fromString(d['staff_role'] as String?) ??
                  UserRole.nurse,
              dayOfWeek: ((d['day_of_week'] as num?) ?? 1).toInt(),
              startTime: (d['start_time'] as String?) ?? '08:00',
              endTime: (d['end_time'] as String?) ?? '16:00',
              isActive: (d['is_active'] as bool?) ?? true,
            );
          }).toList(),
        );
  }

  Stream<List<StaffVisitTask>> watchAssignedTasks() {
    final uid = _currentUid;
    if (uid == null) return const Stream.empty();
    return _db
        .collection('bookings')
        .where('assigned_staff_uid', isEqualTo: uid)
        .orderBy('scheduled_at', descending: false)
        .snapshots()
        .map((snap) => snap.docs.map(_taskFromDoc).toList());
  }

  Future<void> setAvailability(StaffAvailability next) async {
    final uid = _currentUid;
    if (uid == null) return;
    await _db.collection('users').doc(uid).update({
      'availability_status': next.firestoreValue,
    });
  }

  Future<void> updateTaskStatus(
    String bookingId,
    BookingStatus nextStatus,
  ) async {
    await _db.collection('bookings').doc(bookingId).update({
      'status': nextStatus.firestoreValue,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> confirmCodPayment(String bookingId) async {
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

  Future<void> submitMedicalRecord(
    String bookingId,
    MedicalRecordEntry record,
  ) async {
    final sessionUser = _auth.currentUser;
    final uid = sessionUser?.uid ?? '';
    if (uid.isEmpty) {
      throw StateError('Sesi petugas tidak tersedia. Masuk kembali.');
    }

    void ensureSessionUnchanged() {
      if (_auth.currentUser?.uid != uid) {
        throw StateError('Sesi berubah saat lampiran diunggah. Masuk kembali.');
      }
    }

    final bookingDoc = await _db.collection('bookings').doc(bookingId).get();
    final bookingData = bookingDoc.data() ?? const <String, dynamic>{};
    final patientUid = (bookingData['patient_uid'] as String?) ?? '';
    final patientSnapshot =
        (bookingData['patient_snapshot'] as Map<String, dynamic>?) ??
        const <String, dynamic>{};
    final noRmRs = patientSnapshot['no_rm_rs'] as String?;

    final userDoc = await _db.collection('users').doc(uid).get();
    final staffName =
        (userDoc.data()?['full_name'] as String?) ??
        _auth.currentUser?.displayName ??
        'Petugas Medis';

    final folder = record.recordType == 'lab_result'
        ? 'lab_results'
        : 'clinical_attachments';

    final attachmentUrls = <String>[];
    final attachmentMetadata = <Map<String, dynamic>>[];
    for (final pathOrName in record.attachmentNames) {
      final file = File(pathOrName);
      if (await file.exists()) {
        ensureSessionUnchanged();
        final fileName = pathOrName.split(Platform.pathSeparator).last;
        final requestedPath = '$folder/$patientUid/$bookingId/$fileName';
        final extension = fileName.toLowerCase().split('.').last;
        final contentType = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'pdf' => 'application/pdf',
          _ => 'application/octet-stream',
        };
        late final Uint8List bytes;
        try {
          bytes = await file.readAsBytes();
        } on FileSystemException {
          throw StateError('Lampiran lokal tidak dapat dibaca.');
        }
        final storage = SupabaseStorageService(
          tokenProvider: () async {
            final currentUser = _auth.currentUser;
            if (currentUser?.uid != uid) return null;
            final token = await currentUser!.getIdToken();
            if (_auth.currentUser?.uid != uid) return null;
            return token;
          },
        );
        late final StorageUploadResult result;
        try {
          result = await storage.uploadFile(
            path: requestedPath,
            bytes: bytes,
            fileName: fileName,
            contentType: contentType,
          );
        } on StorageApiException catch (error) {
          final message = switch (error.statusCode) {
            401 => 'Sesi petugas tidak tersedia atau sudah kedaluwarsa.',
            403 => 'Akses unggah lampiran untuk booking ini ditolak.',
            413 => 'Ukuran lampiran melebihi batas 10 MB.',
            415 => 'Format atau isi lampiran tidak didukung.',
            _ => 'Lampiran gagal diunggah. Periksa koneksi lalu coba lagi.',
          };
          throw StateError(message);
        } finally {
          storage.dispose();
        }

        ensureSessionUnchanged();
        if (!result.success ||
            result.path.trim().isEmpty ||
            result.path != requestedPath) {
          throw StateError('Path hasil unggah lampiran tidak valid.');
        }
        final stat = await file.stat();
        // Store the Storage path. Download URLs contain bearer-like tokens and
        // cannot be safely validated by Firestore Rules.
        attachmentUrls.add(result.path);
        attachmentMetadata.add({
          'storage_path': result.path,
          'content_type': contentType,
          'size': stat.size,
        });
      } else {
        throw StateError(
          'Lampiran harus berupa file lokal yang dapat diunggah.',
        );
      }
    }

    ensureSessionUnchanged();
    final recordRef = _db.collection('medical_records').doc();
    await recordRef.set({
      'booking_id': bookingId,
      'patient_uid': patientUid,
      'no_rm_rs': noRmRs,
      'staff_uid': uid,
      'staff_name': staffName,
      'record_type': record.recordType,
      'vital_signs': record.vitalSigns == null
          ? null
          : {
              'blood_pressure': record.vitalSigns!.bloodPressure,
              'heart_rate': record.vitalSigns!.heartRate,
              'temperature': record.vitalSigns!.temperature,
              'respiratory_rate': record.vitalSigns!.respiratoryRate,
              'spo2': record.vitalSigns!.spo2,
            },
      'clinical_notes': record.clinicalNotes,
      'attachment_urls': attachmentUrls,
      'attachment_metadata': attachmentMetadata,
      'created_at': FieldValue.serverTimestamp(),
    });
  }

  StaffVisitTask _taskFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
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
    final scheduledRaw = data['scheduled_at'];
    final scheduledAt = scheduledRaw is Timestamp
        ? scheduledRaw.toDate()
        : DateTime.now();

    return StaffVisitTask(
      bookingId: doc.id,
      bookingNumber: (data['booking_number'] as String?) ?? doc.id,
      assignedRole: _roleFromCategory(data['category_id'] as String?),
      patientName: (patientSnapshot['full_name'] as String?) ?? '-',
      patientPhone: (patientSnapshot['phone_number'] as String?) ?? '-',
      noRmRs: patientSnapshot['no_rm_rs'] as String?,
      fullAddress: (addressSnapshot['full_address'] as String?) ?? '-',
      district: (addressSnapshot['district'] as String?) ?? 'Tambolaka',
      latitude: coords?.latitude ?? -9.4281,
      longitude: coords?.longitude ?? 119.2403,
      distanceFromRsKm: ((addressSnapshot['distance_from_rs_km'] as num?) ?? 0)
          .toDouble(),
      packageName: (data['package_name'] as String?) ?? '',
      scheduledAt: scheduledAt,
      patientNotes: data['patient_notes'] as String?,
      prescriptionLabel: data['prescription_url'] as String?,
      status: _parseBookingStatus(data['status'] as String?),
      paymentMethod: _parsePaymentMethod(paymentSummary['method'] as String?),
      paymentStatus: _parsePaymentStatus(paymentSummary['status'] as String?),
      grandTotal: ((pricing['grand_total'] as num?) ?? 0).toInt(),
    );
  }

  UserRole _roleFromCategory(String? categoryId) {
    switch (categoryId) {
      case 'fisioterapi':
        return UserRole.physiotherapist;
      case 'lab':
        return UserRole.labAnalyst;
      case 'farmasi':
        return UserRole.courier;
      case 'keperawatan':
      default:
        return UserRole.nurse;
    }
  }

  BookingStatus _parseBookingStatus(String? value) {
    for (final s in BookingStatus.values) {
      if (s.firestoreValue == value) return s;
    }
    return BookingStatus.assigned;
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
