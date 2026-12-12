import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/core/config/app_config.dart';

void main() {
  test('patient commit accepts patient and rejects an internal role', () {
    final notifier = AuthSessionNotifier();
    addTearDown(notifier.dispose);

    notifier.acceptPatientSession(
      const UserSession(
        uid: 'patient-1',
        fullName: 'Patient',
        role: UserRole.patient,
      ),
    );
    expect(notifier.currentUser?.role, UserRole.patient);

    notifier.acceptPatientSession(
      const UserSession(
        uid: 'staff-1',
        fullName: 'Staff',
        role: UserRole.nurse,
      ),
    );
    expect(notifier.currentUser, isNull);
  });

  test('demo session is unavailable outside dev flavor', () {
    final previous = AppConfig.current;
    addTearDown(() => AppConfig.current = previous);
    AppConfig.current = AppConfig.prod;

    final notifier = AuthSessionNotifier();
    addTearDown(notifier.dispose);
    notifier.signInAsDemo(UserRole.patient);

    expect(notifier.currentUser, isNull);
  });
}
