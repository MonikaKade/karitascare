import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/auth/user_role.dart';
import '../../../core/config/app_config.dart';

/// Result of initiating a phone OTP verification request.
class OtpDispatchResult {
  const OtpDispatchResult({
    required this.phoneNumber,
    this.verificationId,
    this.resendToken,
    this.isDemoMode = false,
  });

  final String phoneNumber;
  final String? verificationId;
  final int? resendToken;
  final bool isDemoMode;
}

/// Patient authentication service supporting Firebase Auth + local demo fallback.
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
      if (kIsWeb) {
        throw StateError(
          AppConfig.firebaseInitializationError ??
              'Firebase belum tersedia di browser. Muat ulang aplikasi atau periksa konfigurasi Web.',
        );
      }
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
      if (!doc.exists || data == null) {
        await FirebaseAuth.instance.signOut();
        throw StateError(
          'Akun terdaftar pada Firebase Authentication, tetapi profil pengguna tidak ditemukan di Firestore.',
        );
      }
      final role =
          UserRole.fromString(data['role'] as String?) ?? UserRole.patient;
      final isActive = (data['is_active'] as bool?) ?? true;
      if (!isActive) {
        await FirebaseAuth.instance.signOut();
        throw StateError('Akun Anda sedang dinonaktifkan oleh admin RS.');
      }

      await syncFcmToken(user.uid);

      return _sessionFromUserDoc(user, data, role, isActive);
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
      if (kIsWeb) {
        throw StateError(
          AppConfig.firebaseInitializationError ??
              'Firebase belum tersedia di browser. Muat ulang aplikasi atau periksa konfigurasi Web.',
        );
      }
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

      final fcmToken = await _fetchFcmTokenSafe();
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'uid': user.uid,
          'role': UserRole.patient.firestoreValue,
          'full_name': fullName.trim(),
          'phone_number': normalizedPhone,
          'email': email.trim(),
          'no_rm_rs': (trimmedRm != null && trimmedRm.isNotEmpty)
              ? trimmedRm
              : null,
          'birth_date': birthDate != null
              ? Timestamp.fromDate(birthDate)
              : null,
          'gender': gender,
          'active_task_count_today': 0,
          'fcm_token': fcmToken ?? '',
          'is_active': true,
          'created_at': FieldValue.serverTimestamp(),
        });
      } catch (error) {
        await user.delete();
        await FirebaseAuth.instance.signOut();
        throw StateError(
          'Registrasi gagal menyimpan profil. Periksa koneksi lalu coba lagi.',
        );
      }

      try {
        await user.sendEmailVerification();
      } on FirebaseAuthException catch (error) {
        await FirebaseAuth.instance.signOut();
        throw StateError(
          'Akun sudah dibuat, tetapi email verifikasi gagal dikirim. '
          '${_mapFirebaseAuthError(error)} Kamu dapat mengirim ulang dari halaman masuk.',
        );
      }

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
      if (kIsWeb) {
        throw StateError(
          AppConfig.firebaseInitializationError ??
              'Firebase belum tersedia di browser.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  Future<void> resendEmailVerification({
    required String email,
    required String password,
  }) async {
    if (!_hasFirebase) {
      throw StateError(
        AppConfig.firebaseInitializationError ??
            'Email verifikasi hanya dapat dikirim saat Firebase tersedia.',
      );
    }

    var signedInForResend = false;
    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      signedInForResend = true;
      final user = credential.user;
      if (user == null) {
        throw StateError('Akun tidak ditemukan.');
      }
      await user.reload();
      final refreshedUser = FirebaseAuth.instance.currentUser ?? user;
      if (refreshedUser.emailVerified) {
        throw StateError('Email akun ini sudah diverifikasi.');
      }
      await refreshedUser.sendEmailVerification();
    } on FirebaseAuthException catch (error) {
      throw StateError(_mapFirebaseAuthError(error));
    } finally {
      if (signedInForResend) {
        await FirebaseAuth.instance.signOut();
      }
    }
  }

  Future<OtpDispatchResult> requestPhoneOtp(
    String phoneNumber, {
    int? forceResendingToken,
  }) async {
    final normalized = normalizeIndonesianPhone(phoneNumber);
    if (!_hasFirebase) {
      if (kIsWeb) {
        throw StateError(
          AppConfig.firebaseInitializationError ??
              'Firebase belum tersedia di browser.',
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return OtpDispatchResult(
        phoneNumber: normalized,
        verificationId: 'demo-verification-id',
        isDemoMode: true,
      );
    }

    final completer = Completer<OtpDispatchResult>();
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: normalized,
      forceResendingToken: forceResendingToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (PhoneAuthCredential credential) async {
        // Android auto-retrieval; sign in silently if caller hasn't received codeSent yet.
        try {
          await FirebaseAuth.instance.signInWithCredential(credential);
        } catch (_) {
          // Handled via manual OTP fallback if needed.
        }
      },
      verificationFailed: (FirebaseAuthException e) {
        if (!completer.isCompleted) {
          completer.completeError(StateError(_mapFirebaseAuthError(e)));
        }
      },
      codeSent: (String verificationId, int? resendToken) {
        if (!completer.isCompleted) {
          completer.complete(
            OtpDispatchResult(
              phoneNumber: normalized,
              verificationId: verificationId,
              resendToken: resendToken,
              isDemoMode: false,
            ),
          );
        }
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        if (!completer.isCompleted) {
          completer.complete(
            OtpDispatchResult(
              phoneNumber: normalized,
              verificationId: verificationId,
              isDemoMode: false,
            ),
          );
        }
      },
    );
    return completer.future;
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
      if (kIsWeb) {
        throw StateError(
          AppConfig.firebaseInitializationError ??
              'Firebase belum tersedia di browser.',
        );
      }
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
      final normalizedPhone = normalizeIndonesianPhone(
        user.phoneNumber ?? phoneNumber,
      );
      final userRef = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid);
      final doc = await userRef.get();

      if (!doc.exists) {
        final fcmToken = await _fetchFcmTokenSafe();
        final fallbackName =
            (user.displayName != null && user.displayName!.trim().isNotEmpty)
            ? user.displayName!.trim()
            : 'Pasien Karitas';
        await userRef.set({
          'uid': user.uid,
          'role': UserRole.patient.firestoreValue,
          'full_name': fallbackName,
          'phone_number': normalizedPhone,
          'email': user.email ?? '',
          'no_rm_rs': null,
          'birth_date': null,
          'gender': null,
          'active_task_count_today': 0,
          'fcm_token': fcmToken ?? '',
          'is_active': true,
          'created_at': FieldValue.serverTimestamp(),
        });
        return UserSession(
          uid: user.uid,
          fullName: fallbackName,
          email: user.email,
          phoneNumber: normalizedPhone,
          role: UserRole.patient,
        );
      }

      final data = doc.data();
      final role =
          UserRole.fromString(data?['role'] as String?) ?? UserRole.patient;
      final isActive = (data?['is_active'] as bool?) ?? true;
      if (!isActive) {
        await FirebaseAuth.instance.signOut();
        throw StateError('Akun Anda sedang dinonaktifkan oleh admin RS.');
      }

      await syncFcmToken(user.uid);
      return _sessionFromUserDoc(user, data, role, isActive);
    } on FirebaseAuthException catch (e) {
      throw StateError(_mapFirebaseAuthError(e));
    }
  }

  /// Reads the current FCM token and stores it on `users/{uid}.fcm_token`.
  Future<void> syncFcmToken(String uid) async {
    if (!_hasFirebase || uid.startsWith('demo-')) return;
    final token = await _fetchFcmTokenSafe();
    if (token == null || token.isEmpty) return;
    try {
      await FirebaseFirestore.instance.collection('users').doc(uid).update({
        'fcm_token': token,
      });
    } catch (_) {
      // Ignore transient Firestore/network failures during token sync.
    }
  }

  /// Subscribes to FCM token refresh events and persists updates to `users/{uid}`.
  StreamSubscription<String>? listenFcmTokenRefresh(String uid) {
    if (!_hasFirebase || uid.startsWith('demo-')) return null;
    try {
      return FirebaseMessaging.instance.onRegistered.listen((token) async {
        if (token.isEmpty) return;
        try {
          await FirebaseFirestore.instance.collection('users').doc(uid).update({
            'fcm_token': token,
          });
        } catch (_) {
          // Ignore transient token refresh failures.
        }
      });
    } catch (_) {
      return null;
    }
  }

  Future<String?> _fetchFcmTokenSafe() async {
    try {
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (_) {
      return null;
    }
  }

  UserSession _sessionFromUserDoc(
    User user,
    Map<String, dynamic>? data,
    UserRole role,
    bool isActive,
  ) {
    final birthTs = data?['birth_date'];
    return UserSession(
      uid: user.uid,
      fullName:
          (data?['full_name'] as String?) ??
          user.displayName ??
          'Pasien Karitas',
      email: (data?['email'] as String?) ?? user.email,
      phoneNumber: (data?['phone_number'] as String?) ?? user.phoneNumber,
      noRmRs: data?['no_rm_rs'] as String?,
      birthDate: birthTs is Timestamp ? birthTs.toDate() : null,
      gender: data?['gender'] as String?,
      role: role,
      isActive: isActive,
    );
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
      case 'operation-not-allowed':
      case 'admin-restricted-operation':
        return 'Metode autentikasi ini belum diaktifkan. Gunakan email dan kata sandi atau hubungi admin RS.';
      case 'sms-region-not-allowed':
      case 'region-not-allowed':
        return 'Pengiriman SMS OTP untuk wilayah ini belum diaktifkan. Gunakan email dan kata sandi.';
      case 'quota-exceeded':
        return 'Batas pengiriman kode atau email verifikasi tercapai. Coba kembali nanti.';
      case 'network-request-failed':
        return 'Koneksi bermasalah. Periksa internet lalu coba lagi.';
      default:
        return 'Autentikasi gagal. Periksa data masuk dan koneksi, lalu coba lagi.';
    }
  }
}
