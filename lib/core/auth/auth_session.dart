import 'package:flutter/foundation.dart';

import 'user_role.dart';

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
  UserSession? _currentUser;
  bool _isInitialized = false;

  UserSession? get currentUser => _currentUser;
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _currentUser != null && _currentUser!.isActive;

  void markInitialized() {
    if (_isInitialized) return;
    _isInitialized = true;
    notifyListeners();
  }

  void setSession(UserSession? session) {
    _currentUser = session;
    _isInitialized = true;
    notifyListeners();
  }

  /// Helper for local UI testing before Firebase Auth is connected.
  void signInAsDemo(UserRole role) {
    setSession(
      UserSession(
        uid: 'demo-${role.firestoreValue}',
        fullName: 'Demo ${role.displayName}',
        role: role,
      ),
    );
  }

  void signOut() {
    _currentUser = null;
    _isInitialized = true;
    notifyListeners();
  }
}
