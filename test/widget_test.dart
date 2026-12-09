import 'package:flutter_test/flutter_test.dart';

import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/main.dart';

void main() {
  test('UserRole.fromString parses all 7 Firestore role values', () {
    expect(UserRole.fromString('patient'), UserRole.patient);
    expect(UserRole.fromString('admin'), UserRole.admin);
    expect(UserRole.fromString('nurse'), UserRole.nurse);
    expect(UserRole.fromString('physiotherapist'), UserRole.physiotherapist);
    expect(UserRole.fromString('lab_analyst'), UserRole.labAnalyst);
    expect(UserRole.fromString('pharmacist'), UserRole.pharmacist);
    expect(UserRole.fromString('courier'), UserRole.courier);
    expect(UserRole.fromString('unknown'), isNull);
  });

  testWidgets('Unauthenticated user is redirected to LoginScreen', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..markInitialized();
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    expect(find.text('Masuk ke KaritasCare'), findsOneWidget);
  });

  testWidgets('Field staff role routes to StaffShell with 4 tabs', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.nurse);
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    expect(find.text('Daftar Tugas'), findsWidgets);
    expect(find.text('Perawat'), findsOneWidget);
    expect(find.text('Tugas'), findsOneWidget);
    expect(find.text('Jadwal Shift'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);

    await tester.tap(find.text('Jadwal Shift'));
    await tester.pumpAndSettle();
    expect(
      find.text('Jadwal dinas mingguan petugas RS Karitas Weetabula.'),
      findsOneWidget,
    );
  });

  testWidgets('Pharmacist role routes to PharmacistShell with 4 tabs', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.pharmacist);
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    expect(find.text('Antrean Resep'), findsWidgets);
    expect(find.text('Siap Kirim'), findsOneWidget);

    await tester.tap(find.text('Siap Kirim'));
    await tester.pumpAndSettle();
    expect(
      find.text('Penyiapan paket obat & pemicu auto-matching kurir RS.'),
      findsOneWidget,
    );
  });

  testWidgets('Admin role routes to AdminShell and supports sign out', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.admin);
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    expect(find.text('Dashboard Admin'), findsWidgets);
    expect(find.text('Pesanan'), findsOneWidget);
    expect(find.text('Kelola Data'), findsOneWidget);
    expect(find.text('Laporan SIMRS'), findsOneWidget);

    await tester.tap(find.text('Laporan SIMRS'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ekspor rekapitulasi tindakan & hasil lab ke CSV/PDF.'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke KaritasCare'), findsOneWidget);
  });
}
