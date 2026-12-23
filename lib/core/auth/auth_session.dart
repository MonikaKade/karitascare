import 'package:flutter/foundation.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import 'user_role.dart';
import '../config/app_config.dart';

/// Authenticated user session metadata used for role-based routing.
class UserSession {
  const UserSession({
    required this.uid,
    required this.fullName,
    required this.role,
    this.email,
    this.phoneNumber,
    this.noRmRs,
    this.birthDate,
    this.gender,
    this.isActive = true,
  });

  final String uid;
  final String fullName;
  final UserRole role;
  final String? email;
  final String? phoneNumber;
  final String? noRmRs;
  final DateTime? birthDate;
  final String? gender;
  final bool isActive;
}

/// Holds the active session and notifies [GoRouter] on auth/role changes.
class AuthSessionNotifier extends ChangeNotifier {
  static const internalRoles = <UserRole>{
    UserRole.admin,
    UserRole.nurse,
    UserRole.physiotherapist,
    UserRole.labAnalyst,
    UserRole.pharmacist,
    UserRole.courier,
  };

  static bool isInternalRole(UserRole role) => internalRoles.contains(role);
  UserSession? _currentUser;
  bool _isInitialized = false;

final Duration _splashDuration;

AuthSessionNotifier({
  Duration splashDuration = Duration.zero,
}) : _splashDuration = splashDuration;
final Stopwatch _startupTimer = Stopwatch()..start();
Timer? _splashTimer;
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>?
  _userDocumentSubscription;
  StreamSubscription<String>? _fcmTokenSubscription;
  int _authGeneration = 0;

  UserSession? get currentUser => _currentUser;
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _currentUser != null && _currentUser!.isActive;

 void markInitialized() {
  if (_isInitialized) return;

  final remaining = _splashDuration - _startupTimer.elapsed;

  if (remaining > Duration.zero) {
    _splashTimer ??= Timer(remaining, () {
      _splashTimer = null;
      markInitialized();
    });
    return;
  }

  _isInitialized = true;
  notifyListeners();
}

  void startAuthListener() {
    if (Firebase.apps.isEmpty) {
      markInitialized();
      return;
    }

    _authSubscription ??= FirebaseAuth.instance.authStateChanges().listen(
      (firebaseUser) async {
        final generation = ++_authGeneration;
        await _fcmTokenSubscription?.cancel();
        _fcmTokenSubscription = null;
        await _userDocumentSubscription?.cancel();
        _userDocumentSubscription = null;

        if (firebaseUser == null) {
          setSession(null);
          return;
        }

        try {
          // authStateChanges restores local credentials, but Firebase account
          // disable/delete events do not necessarily emit a new auth event.
          await firebaseUser.reload();
        } on FirebaseAuthException catch (error) {
          if (generation != _authGeneration) return;
          if (error.code == 'user-disabled' ||
              error.code == 'user-not-found') {
            await _rejectFirebaseUser(generation);
          } else {
            // A network/auth service failure must not open a protected shell.
            setSession(null);
          }
          return;
        } catch (_) {
          if (generation == _authGeneration) setSession(null);
          return;
        }
        if (generation != _authGeneration ||
            FirebaseAuth.instance.currentUser?.uid != firebaseUser.uid) {
          return;
        }

        // Keep the startup gate unresolved until the restored Firebase user is
        // validated against Firestore. This prevents a persisted, unvalidated
        // user from being routed to Login before their role is loaded.
        if (_isInitialized) {
          setSession(null);
        } else {
          _currentUser = null;
        }
        _userDocumentSubscription = FirebaseFirestore.instance
            .collection('users')
            .doc(firebaseUser.uid)
            .snapshots(includeMetadataChanges: true)
            .listen(
              (snapshot) async {
                if (generation != _authGeneration) return;
                // A cached profile can be stale after an administrator disables
                // an account. Only a server-confirmed profile may open a shell.
                if (snapshot.metadata.isFromCache) {
                  if (_isInitialized) setSession(null);
                  return;
                }
                final data = snapshot.data();
                if (!snapshot.exists || data == null) {
                  await _rejectFirebaseUser(generation);
                  return;
                }

                final role = UserRole.fromString(data['role'] as String?);
                final isActive = data['is_active'] == true;
                if (role == null || !isActive) {
                  await _rejectFirebaseUser(generation);
                  return;
                }

                setSession(
                  UserSession(
                    uid: firebaseUser.uid,
                    fullName:
                        (data['full_name'] as String?) ??
                        firebaseUser.displayName ??
                        '-',
                    role: role,
                    email: (data['email'] as String?) ?? firebaseUser.email,
                    phoneNumber: data['phone_number'] as String?,
                    noRmRs: data['no_rm_rs'] as String?,
                    birthDate: data['birth_date'] is DateTime
                        ? data['birth_date'] as DateTime
                        : data['birth_date'] is Timestamp
                        ? (data['birth_date'] as Timestamp).toDate()
                        : null,
                    gender: data['gender'] as String?,
                    isActive: true,
                  ),
                );
              },
              onError: (Object error, StackTrace stackTrace) {
                if (generation != _authGeneration) return;
                if (error is FirebaseException &&
                    error.code == 'permission-denied') {
                  unawaited(_rejectFirebaseUser(generation));
                } else {
                  setSession(null);
                }
              },
            );

        await _syncFcmToken(firebaseUser.uid);
      },
      onError: (_) {
        ++_authGeneration;
        setSession(null);
      },
    );
  }

  Future<void> _rejectFirebaseUser(int generation) async {
    if (generation != _authGeneration) return;
    setSession(null);
    try {
      await FirebaseAuth.instance.signOut();
    } finally {
      if (generation == _authGeneration) setSession(null);
    }
  }

  Future<void> _syncFcmToken(String uid) async {
    try {
      // ignore: deprecated_member_use
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(uid).update({
          'fcm_token': token,
        });
      }
      await FirebaseMessaging.instance.register();
      _fcmTokenSubscription = FirebaseMessaging.instance.onRegistered.listen((
        token,
      ) async {
        if (token.isEmpty) return;
        await FirebaseFirestore.instance.collection('users').doc(uid).update({
          'fcm_token': token,
        });
      });
    } catch (_) {
      // Transient FCM/Firestore failures must not block authentication.
    }
  }

 void setSession(UserSession? session) {
  _currentUser = session;

  if (!_isInitialized) {
    markInitialized();
  } else {
    notifyListeners();
  }
}

  /// Commits a session returned by the patient auth contract only when it is
  /// explicitly a patient session. This also invalidates older auth callbacks.
  void acceptPatientSession(UserSession session) {
    if (session.role != UserRole.patient) {
      setSession(null);
      return;
    }
    ++_authGeneration;
    setSession(session);
  }

  Future<UserSession> signInInternalWithEmail({
    required String email,
    required String password,
  }) async {
    if (Firebase.apps.isEmpty) {
      throw StateError('Firebase belum tersedia untuk login petugas RS.');
    }

    try {
      final generation = ++_authGeneration;
      setSession(null);
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final firebaseUser = credential.user;
      if (firebaseUser == null) {
        throw StateError('Akun Firebase tidak tersedia.');
      }

      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUser.uid)
          .get();
      final data = snapshot.data();
      final role = UserRole.fromString(data?['role'] as String?);
      final isActive = data?['is_active'] == true;
      if (!snapshot.exists ||
          data == null ||
          role == null ||
          !isInternalRole(role) ||
          !isActive) {
        await _rejectFirebaseUser(generation);
        throw StateError('Akun bukan petugas internal aktif yang valid.');
      }
      // authStateChanges may deliver the same successful sign-in while this
      // method is resolving its document. Only reject when a different
      // Firebase user (or logout) superseded this request.
      if (generation != _authGeneration &&
          FirebaseAuth.instance.currentUser?.uid != firebaseUser.uid) {
        throw StateError('Login dibatalkan oleh perubahan autentikasi lain.');
      }

      final session = UserSession(
        uid: firebaseUser.uid,
        fullName:
            (data['full_name'] as String?) ?? firebaseUser.displayName ?? '-',
        role: role,
        email: (data['email'] as String?) ?? firebaseUser.email,
        phoneNumber: data['phone_number'] as String?,
        noRmRs: data['no_rm_rs'] as String?,
        birthDate: data['birth_date'] is Timestamp
            ? (data['birth_date'] as Timestamp).toDate()
            : null,
        gender: data['gender'] as String?,
        isActive: true,
      );
      setSession(session);
      return session;
    } on FirebaseAuthException {
      ++_authGeneration;
      setSession(null);
      rethrow;
    } on FirebaseException catch (error) {
      ++_authGeneration;
      setSession(null);
      if (error.code == 'permission-denied') {
        try {
          await FirebaseAuth.instance.signOut();
        } finally {
          setSession(null);
        }
      }
      // Network/unavailable/timeout errors do not prove that the account is
      // invalid, so keep Firebase Auth signed in for a later retry.
      rethrow;
    } catch (_) {
      ++_authGeneration;
      try {
        if (FirebaseAuth.instance.currentUser != null) {
          await FirebaseAuth.instance.signOut();
        }
      } finally {
        setSession(null);
      }
      rethrow;
    }
  }

  /// Helper for local UI testing before Firebase Auth is connected.
  void signInAsDemo(UserRole role) {
    if (!AppConfig.current.isDev) return;
    setSession(
      UserSession(
        uid: 'demo-${role.firestoreValue}',
        fullName: 'Demo ${role.displayName}',
        role: role,
      ),
    );
  }

  Future<void> signOut() async {
    ++_authGeneration;
    await _userDocumentSubscription?.cancel();
    _userDocumentSubscription = null;
    if (Firebase.apps.isNotEmpty) {
      await FirebaseAuth.instance.signOut();
    }
    setSession(null);
  }

 @override
void dispose() {
  _splashTimer?.cancel();
  _authSubscription?.cancel();
  _userDocumentSubscription?.cancel();
  _fcmTokenSubscription?.cancel();
  super.dispose();
}
}
