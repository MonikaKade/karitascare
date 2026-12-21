import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/patient/data/checkout_submission.dart';
import 'package:karitascare/features/patient/data/patient_portal_repository.dart';

void main() {
  final bytes = Uint8List.fromList([1, 2, 3]);
  final missing = FirebaseException(
    plugin: 'firebase_storage',
    code: 'object-not-found',
  );

  test('COD mengabaikan bukti lama dari QRIS', () async {
    await CheckoutSubmission().submit(
      qris: false,
      proofName: 'lama.png',
      proofBytes: bytes,
      create: () async => 'booking',
      attach: (_, _) async => fail('COD tidak boleh mengunggah bukti'),
    );
    final data = PatientPortalRepository.buildPaymentPayload(
      bookingId: 'booking',
      patientUid: 'patient',
      method: 'cod',
      amount: 25000,
      qrisProofUrl: 'stale',
      createdAt: 'test',
    );
    expect(data['qris_proof_url'], isNull);
    expect(data['status'], 'unpaid');
  });

  test('QRIS tanpa bukti opsional tidak memanggil Storage', () async {
    var bookings = 0;
    await CheckoutSubmission().submit(
      qris: true,
      create: () async {
        bookings++;
        return 'booking';
      },
      attach: (_, _) async => fail('Tidak ada bukti'),
    );
    expect(bookings, 1);
  });

  test('Upload setelah commit dan ulang tanpa membuat pesanan kedua', () async {
    final submission = CheckoutSubmission();
    final calls = <String>[];
    Future<void> submit() => submission.submit(
      qris: true,
      proofName: 'Bukti Uji.JpG',
      proofBytes: bytes,
      create: () async {
        calls.add('commit');
        return 'original';
      },
      attach: (id, proof) async {
        calls.add(id);
        expect(proof.name, 'Bukti_Uji.jpg');
        expect(proof.contentType, 'image/jpeg');
        if (calls.length == 2) throw missing;
      },
    );
    await expectLater(submit(), throwsA(same(missing)));
    expect(submission.awaitingProof, isTrue);
    expect(
      checkoutError(missing, awaitingProof: true),
      contains('Pesanan sudah dibuat'),
    );
    await expectLater(
      submission.submit(
        qris: true,
        create: () async => fail('Duplikasi'),
        attach: (_, _) async => fail('Tidak ada bukti'),
      ),
      throwsFormatException,
    );
    await submit();
    expect(calls, ['commit', 'original', 'original']);
    expect(submission.awaitingProof, isFalse);
  });

  test(
    'Retry resep memakai booking yang sama dan tidak membuat ulang',
    () async {
      final submission = CheckoutSubmission();
      var creates = 0;
      var prescriptionUploads = 0;
      final attachedIds = <String>[];

      Future<void> submit() => submission.submit(
        qris: true,
        requiresPrescription: true,
        prescriptionName: 'resep.pdf',
        prescriptionBytes: bytes,
        proofName: 'bukti.png',
        proofBytes: bytes,
        create: () async {
          creates++;
          return 'booking-original';
        },
        attachPrescription: (id, file) async {
          attachedIds.add(id);
          prescriptionUploads++;
          if (prescriptionUploads == 1) throw missing;
        },
        attach: (id, file) async => attachedIds.add(id),
      );

      await expectLater(submit(), throwsA(same(missing)));
      expect(submission.awaitingPrescription, isTrue);
      await submit();

      expect(creates, 1);
      expect(attachedIds, [
        'booking-original',
        'booking-original',
        'booking-original',
      ]);
      expect(submission.awaitingSubmission, isFalse);
    },
  );

  test(
    'QRIS gagal setelah resep sukses dan retry tidak membuat booking baru',
    () async {
      final submission = CheckoutSubmission();
      var creates = 0;
      var attaches = 0;
      final ids = <String>[];

      Future<void> submit() => submission.submit(
        qris: true,
        requiresPrescription: true,
        prescriptionName: 'resep.pdf',
        prescriptionBytes: bytes,
        proofName: 'bukti.png',
        proofBytes: bytes,
        create: () async {
          creates++;
          return 'booking-original';
        },
        attachPrescription: (id, file) async => ids.add(id),
        attach: (id, file) async {
          ids.add(id);
          attaches++;
          if (attaches == 1) throw missing;
        },
      );

      await expectLater(submit(), throwsA(same(missing)));
      expect(submission.awaitingProof, isTrue);
      await submit();

      expect(creates, 1);
      expect(ids, ['booking-original', 'booking-original', 'booking-original']);
      expect(submission.awaitingSubmission, isFalse);
    },
  );

  test(
    'Kegagalan dokumen wajib tidak diperlakukan sebagai booking sukses',
    () async {
      final submission = CheckoutSubmission();
      await expectLater(
        submission.submit(
          qris: true,
          proofName: 'bukti.png',
          proofBytes: bytes,
          create: () async => throw missing,
          attach: (_, _) async => fail('Pesanan belum ada'),
        ),
        throwsA(same(missing)),
      );
      expect(submission.awaitingProof, isFalse);
      expect(checkoutError(missing), contains('Dokumen'));
      expect(checkoutError(missing), isNot(contains('object-not-found')));
    },
  );

  test('Validasi berkas kosong, ukuran maksimal, format dan metadata', () {
    expect(
      () => checkoutFile('bukti.png', Uint8List(0)),
      throwsFormatException,
    );
    expect(
      () => checkoutFile('bukti.png', Uint8List(10485761)),
      throwsFormatException,
    );
    expect(() => checkoutFile('bukti.txt', bytes), throwsFormatException);
    expect(checkoutFile('resep.PDF', bytes).contentType, 'application/pdf');
    expect(checkoutFile('bukti.png', bytes).contentType, 'image/png');
  });
}
