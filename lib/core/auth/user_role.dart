/// All 7 user roles supported by the Karitas Home Care multi-role app.
enum UserRole {
  patient('patient', 'Pasien / Keluarga'),
  admin('admin', 'Admin Home Care'),
  nurse('nurse', 'Perawat'),
  physiotherapist('physiotherapist', 'Fisioterapis'),
  labAnalyst('lab_analyst', 'Analis Laboratorium'),
  pharmacist('pharmacist', 'Petugas Farmasi'),
  courier('courier', 'Pengantar Obat RS');

  const UserRole(this.firestoreValue, this.displayName);

  final String firestoreValue;
  final String displayName;

  /// True for internal field & delivery staff sharing the Staff Shell.
  bool get isFieldStaff =>
      this == UserRole.nurse ||
      this == UserRole.physiotherapist ||
      this == UserRole.labAnalyst ||
      this == UserRole.courier;

  /// Default landing route after login for each role.
  String get homeRoute {
    switch (this) {
      case UserRole.patient:
        return '/patient/home';
      case UserRole.admin:
        return '/admin/dashboard';
      case UserRole.pharmacist:
        return '/pharmacist/queue';
      case UserRole.nurse:
      case UserRole.physiotherapist:
      case UserRole.labAnalyst:
      case UserRole.courier:
        return '/staff/tasks';
    }
  }

  /// Required route prefix for role-based access guard.
  String get allowedPrefix {
    switch (this) {
      case UserRole.patient:
        return '/patient';
      case UserRole.admin:
        return '/admin';
      case UserRole.pharmacist:
        return '/pharmacist';
      case UserRole.nurse:
      case UserRole.physiotherapist:
      case UserRole.labAnalyst:
      case UserRole.courier:
        return '/staff';
    }
  }

  static UserRole? fromString(String? value) {
    if (value == null) return null;
    for (final role in UserRole.values) {
      if (role.firestoreValue == value) return role;
    }
    return null;
  }
}
