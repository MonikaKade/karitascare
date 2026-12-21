import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/core/config/app_config.dart';
import 'package:karitascare/features/auth/presentation/login_screen.dart';

void main() {
  testWidgets('login does not expose the local demo role switcher', (
    tester,
  ) async {
    final previous = AppConfig.current;
    addTearDown(() => AppConfig.current = previous);
    AppConfig.current = AppConfig.dev;

    final notifier = AuthSessionNotifier()..markInitialized();
    addTearDown(notifier.dispose);
    await tester.pumpWidget(
      MaterialApp(home: LoginScreen(authSession: notifier)),
    );

    expect(find.text('Mode Uji Peran (Demo Lokal)'), findsNothing);
    expect(find.textContaining('Masuk sebagai '), findsNothing);
    expect(find.text('Petugas RS'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
  });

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

  test('all six internal roles remain valid dashboard roles', () {
    for (final role in [
      UserRole.admin,
      UserRole.nurse,
      UserRole.physiotherapist,
      UserRole.labAnalyst,
      UserRole.pharmacist,
      UserRole.courier,
    ]) {
      expect(AuthSessionNotifier.isInternalRole(role), isTrue);
      expect(role.homeRoute, isNotEmpty);
      expect(role.allowedPrefix, isNotEmpty);
    }
    expect(AuthSessionNotifier.isInternalRole(UserRole.patient), isFalse);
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
