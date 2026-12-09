import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';

/// Result of initiating a phone OTP verification request.
class OtpDispatchResult {
  const OtpDispatchResult({
    required this.phoneNumber,
    this.verificationId,
    this.isDemoMode = false,
  });

  final String phoneNumber;
  final String? verificationId;
  final bool isDemoMode;
}

/// Patient authentication service supporting Firebase Auth + local demo fallback.
///
/// TODO(BE-Rinanta): Hubungkan seluruh flow auth pasien ke Cloud Firestore
/// (`users/{uid}` + `fcm_token`) setelah `flutterfire configure` selesai.
class PatientAuthService {
  const PatientAuthService();

  bool get _hasFirebase => Firebase.apps.isNotEmpty;

  String normalizeIndonesianPhone(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^0-9+]'), '');
    if (cleaned.startsWith('+62')) return cleaned;
    if (cleaned.startsWith('62')) return '+$cleaned';
    if (cleaned.startsWith('0')) return '+62${cleaned.substring(1)}';
    return '+62$cleaned';
  }

  Future<UserSession> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (!_hasFirebase) {
      // Demo fallback when Firebase is not initialized (local UI & widget test mode).
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final nameFromEmail = email.split('@').first;
      return UserSession(
        uid: 'demo-patient-${email.hashCode.abs()}',
        fullName: nameFromEmail.isEmpty ? 'Pasien Karitas' : nameFromEmail,
        email: email.trim(),
        role: UserRole.patient,
      );
    }

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user!;
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = doc.data();
      final role =
          UserRole.fromString(data?['role'] as String?) ?? UserRole.patient;
      final isActive = (data?['is_active'] as bool?) ?? true;
      if (!isActive) {
        await FirebaseAuth.instance.signOut();
        throw StateError('Akun Anda sedang dinonaktifkan oleh admin RS.');
      }

      return UserSession(
        uid: user.uid,
        fullName:
            (data?['full_name'] as String?) ??
            user.displayName ??
            'Pasien Karitas',
        email: user.email,
        phoneNumber: data?['phone_number'] as String?,
        noRmRs: data?['no_rm_rs'] as String?,
        role: role,
        isActive: isActive,
      );
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  Future<UserSession> registerPatient({
    required String fullName,
    required String phoneNumber,
    required String email,
    required String password,
    String? noRmRs,
    DateTime? birthDate,
    String? gender,
  }) async {
    final normalizedPhone = normalizeIndonesianPhone(phoneNumber);
    final trimmedRm = noRmRs?.trim();

    if (!_hasFirebase) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return UserSession(
        uid: 'demo-patient-${email.hashCode.abs()}',
        fullName: fullName.trim(),
        email: email.trim(),
        phoneNumber: normalizedPhone,
        noRmRs: (trimmedRm != null && trimmedRm.isNotEmpty) ? trimmedRm : null,
        birthDate: birthDate,
        gender: gender,
        role: UserRole.patient,
      );
    }

    try {
      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: email.trim(),
            password: password,
          );
      final user = credential.user!;
      await user.updateDisplayName(fullName.trim());

      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'uid': user.uid,
        'role': UserRole.patient.firestoreValue,
        'full_name': fullName.trim(),
        'phone_number': normalizedPhone,
        'email': email.trim(),
        'no_rm_rs': (trimmedRm != null && trimmedRm.isNotEmpty)
            ? trimmedRm
            : null,
        'birth_date': birthDate != null ? Timestamp.fromDate(birthDate) : null,
        'gender': gender,
        'is_active': true,
        'created_at': FieldValue.serverTimestamp(),
      });

      return UserSession(
        uid: user.uid,
        fullName: fullName.trim(),
        email: email.trim(),
        phoneNumber: normalizedPhone,
        noRmRs: (trimmedRm != null && trimmedRm.isNotEmpty) ? trimmedRm : null,
        birthDate: birthDate,
        gender: gender,
        role: UserRole.patient,
      );
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    if (!_hasFirebase) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  Future<OtpDispatchResult> requestPhoneOtp(String phoneNumber) async {
    final normalized = normalizeIndonesianPhone(phoneNumber);
    if (!_hasFirebase) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return OtpDispatchResult(
        phoneNumber: normalized,
        verificationId: 'demo-verification-id',
        isDemoMode: true,
      );
    }

    // TODO(BE-Rinanta): Sambungkan verifyPhoneNumber callback saat Firebase Phone Auth aktif.
    return OtpDispatchResult(
      phoneNumber: normalized,
      verificationId: 'pending-firebase-phone-auth',
      isDemoMode: false,
    );
  }

  Future<UserSession> verifyPhoneOtp({
    required String phoneNumber,
    required String smsCode,
    String? verificationId,
  }) async {
    if (smsCode.trim().length != 6) {
      throw StateError('Kode OTP harus terdiri dari 6 digit.');
    }

    if (!_hasFirebase || verificationId == 'demo-verification-id') {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      return UserSession(
        uid: 'demo-otp-${phoneNumber.hashCode.abs()}',
        fullName: 'Pasien ($phoneNumber)',
        phoneNumber: phoneNumber,
        role: UserRole.patient,
      );
    }

    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId ?? '',
        smsCode: smsCode.trim(),
      );
      final userCred = await FirebaseAuth.instance.signInWithCredential(
        credential,
      );
      final user = userCred.user!;
      return UserSession(
        uid: user.uid,
        fullName: user.displayName ?? 'Pasien Karitas',
        phoneNumber: user.phoneNumber ?? phoneNumber,
        role: UserRole.patient,
      );
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  String _mapFirebaseAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'user-not-found':
      case 'invalid-credential':
        return 'Email atau kata sandi tidak sesuai.';
      case 'wrong-password':
        return 'Kata sandi yang dimasukkan salah.';
      case 'email-already-in-use':
        return 'Email sudah terdaftar. Silakan masuk.';
      case 'invalid-email':
        return 'Format alamat email tidak valid.';
      case 'weak-password':
        return 'Kata sandi terlalu lemah (minimal 6 karakter).';
      case 'invalid-verification-code':
        return 'Kode OTP tidak valid. Periksa kembali kode Anda.';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Coba beberapa saat lagi.';
      default:
        return e.message ?? 'Terjadi kesalahan autentikasi.';
    }
  }
}
