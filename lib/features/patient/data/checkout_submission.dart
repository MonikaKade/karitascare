import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import '../../../core/storage/supabase_storage_service.dart';

typedef CheckoutFile = ({String name, Uint8List bytes, String contentType});

CheckoutFile checkoutFile(String? name, Uint8List? bytes) {
  final rawName = (name ?? '').trim();
  if (rawName.isEmpty ||
      rawName.length > 200 ||
      rawName.startsWith('.') ||
      rawName.contains('..') ||
      rawName.endsWith('.')) {
    throw const FormatException('Nama lampiran tidak valid');
  }

  final safeName = rawName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final dot = safeName.lastIndexOf('.');
  final extension = dot > 0 && dot < safeName.length - 1
      ? safeName.substring(dot + 1).toLowerCase()
      : '';

  final contentType = switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'pdf' => 'application/pdf',
    _ => null,
  };

  if (dot <= 0 ||
      safeName.substring(0, dot).isEmpty ||
      contentType == null ||
      bytes == null ||
      bytes.isEmpty ||
      bytes.length > 10 * 1024 * 1024) {
    throw const FormatException('Lampiran tidak valid');
  }

  return (
    name: '${safeName.substring(0, dot)}.$extension',
    bytes: bytes,
    contentType: contentType,
  );
}

/// Menjaga booking yang sudah dibuat agar tidak dibuat ulang saat retry.
class CheckoutSubmission {
  String? _bookingId;
  bool _prescriptionUploaded = false;
  bool _proofPending = false;

  bool get awaitingSubmission => _bookingId != null;
  bool get awaitingPrescription => _bookingId != null && !_prescriptionUploaded;
  bool get awaitingProof =>
      _bookingId != null && _prescriptionUploaded && _proofPending;

  Future<void> submit({
    required Future<String> Function() create,
    required Future<void> Function(String, CheckoutFile) attach,
    Future<void> Function(String, CheckoutFile)? attachPrescription,
    required bool qris,
    bool requiresPrescription = false,
    String? prescriptionName,
    Uint8List? prescriptionBytes,
    String? proofName,
    Uint8List? proofBytes,
  }) async {
    final hasPrescription =
        requiresPrescription &&
        ((prescriptionName?.trim().isNotEmpty ?? false) ||
            (prescriptionBytes?.isNotEmpty ?? false));

    final hasProof =
        qris &&
        ((proofName?.trim().isNotEmpty ?? false) ||
            (proofBytes?.isNotEmpty ?? false));

    if (awaitingPrescription && !hasPrescription) {
      throw const FormatException('Resep belum dipilih');
    }

    if (awaitingProof && !hasProof) {
      throw const FormatException('Bukti QRIS belum dipilih');
    }

    final prescription = hasPrescription
        ? checkoutFile(prescriptionName, prescriptionBytes)
        : null;
    final proof = hasProof ? checkoutFile(proofName, proofBytes) : null;

    // Booking dibuat satu kali. ID dipertahankan jika upload berikutnya gagal.
    final id = _bookingId ?? await create();
    _bookingId = id;

    if (requiresPrescription && !_prescriptionUploaded) {
      if (prescription == null || attachPrescription == null) {
        throw const FormatException('Dokumen resep belum tersedia');
      }

      await attachPrescription(id, prescription);
      _prescriptionUploaded = true;
    } else if (!requiresPrescription) {
      _prescriptionUploaded = true;
    }

    if (proof != null) {
      _proofPending = true;
      await attach(id, proof);
      _proofPending = false;
    }

    // Hapus status retry hanya setelah seluruh tahap berhasil.
    _bookingId = null;
    _prescriptionUploaded = false;
    _proofPending = false;
  }
}

String checkoutError(
  Object error, {
  bool awaitingProof = false,
  bool awaitingPrescription = false,
  bool payment = false,
}) {
  if (awaitingPrescription) {
    return 'Pesanan sudah dibuat, tetapi resep belum berhasil diunggah. '
        'Coba kirim ulang. Jangan membuat pesanan baru.';
  }

  if (awaitingProof) {
    return 'Pesanan sudah dibuat, tetapi bukti QRIS belum terkonfirmasi. '
        'Coba kirim ulang. Jangan membuat pesanan baru.';
  }

  if (error is FormatException) {
    return 'Pilih kembali lampiran JPG, PNG atau PDF yang tidak kosong, maksimal 10 MB.';
  }

  if (error is StorageApiException) {
    return switch (error.statusCode) {
      401 =>
        'Sesi masuk tidak tersedia atau sudah kedaluwarsa. Masuk kembali, lalu coba lagi.',
      403 =>
        'Akses untuk mengirim file ditolak. Hubungi RS jika masalah berlanjut.',
      413 =>
        'Ukuran file melebihi batas maksimal 10 MB. Pilih file yang lebih kecil.',
      415 => 'Format file tidak didukung. Gunakan JPG, PNG atau PDF.',
      _ when error.code == 'timeout' || error.code == 'network_error' =>
        'Koneksi penyimpanan bermasalah. Periksa koneksi Anda, lalu coba lagi.',
      _ =>
        payment
            ? 'Bukti QRIS belum berhasil dikirim. Periksa koneksi, lalu coba lagi.'
            : 'Dokumen belum berhasil diunggah. Periksa koneksi, lalu coba lagi.',
    };
  }

  if (error is FirebaseException) {
    if (error.plugin == 'firebase_storage') {
      return payment
          ? 'Bukti QRIS belum berhasil dikirim. Periksa file dan koneksi, lalu coba lagi.'
          : 'Dokumen belum berhasil diunggah. Periksa file dan koneksi, lalu coba lagi. Jika tetap gagal, hubungi RS.';
    }

    if (error.code == 'permission-denied' || error.code == 'unauthenticated') {
      return 'Akses ditolak. Periksa sesi akun Anda atau hubungi RS.';
    }
  }

  return payment
      ? 'Pembayaran belum terkonfirmasi. Periksa status pesanan dan koneksi Anda.'
      : 'Pesanan belum terkonfirmasi. Periksa menu Pesanan dan koneksi Anda sebelum mencoba lagi.';
}
