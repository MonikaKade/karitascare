import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';

typedef CheckoutFile = ({String name, Uint8List bytes, String contentType});

CheckoutFile checkoutFile(String? name, Uint8List? bytes) {
  final safeName = (name ?? '').trim().replaceAll(
    RegExp(r'[^a-zA-Z0-9._-]'),
    '_',
  );
  final dot = safeName.lastIndexOf('.');
  final extension = dot > 0 ? safeName.substring(dot + 1).toLowerCase() : '';
  final contentType = switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'png' => 'image/png',
    'pdf' => 'application/pdf',
    _ => null,
  };
  if (contentType == null ||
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

// One instance per checkout. A failed proof upload must not repeat the booking.
class CheckoutSubmission {
  String? _bookingId;
  bool get awaitingProof => _bookingId != null;

  Future<void> submit({
    required Future<String> Function() create,
    required Future<void> Function(String, CheckoutFile) attach,
    required bool qris,
    String? proofName,
    Uint8List? proofBytes,
  }) async {
    final hasProof =
        qris &&
        ((proofName?.trim().isNotEmpty ?? false) ||
            (proofBytes?.isNotEmpty ?? false));
    if (awaitingProof && !hasProof) {
      throw const FormatException('Bukti QRIS belum dipilih');
    }
    final proof = hasProof ? checkoutFile(proofName, proofBytes) : null;
    final id = _bookingId ?? await create();
    if (proof != null) {
      _bookingId = id;
      await attach(id, proof);
      _bookingId = null;
    }
  }
}

String checkoutError(
  Object error, {
  bool awaitingProof = false,
  bool payment = false,
}) {
  if (awaitingProof) {
    return 'Pesanan sudah dibuat, tetapi bukti QRIS belum terkonfirmasi. '
        'Coba kirim ulang di sini atau melalui Pesanan. Jangan buat pesanan baru.';
  }
  if (error is FormatException) {
    return 'Pilih kembali lampiran JPG, PNG atau PDF yang tidak kosong, maksimal 10 MB.';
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
