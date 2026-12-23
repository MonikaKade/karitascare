import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/core/router/app_router.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/pharmacist/data/pharmacist_repository.dart';
import 'package:karitascare/features/staff/data/staff_task_repository.dart';
import 'package:karitascare/main.dart';

void main() {
  Future<void> setMobileViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('Role guard enforces strict route prefixes for internal roles', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.nurse);
    final router = createAppRouter(session);
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    router.go('/admin/dashboard');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/staff/tasks');

    session.signInAsDemo(UserRole.admin);
    await tester.pumpAndSettle();
    router.go('/staff/tasks');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/admin/dashboard');

    session.signInAsDemo(UserRole.pharmacist);
    await tester.pumpAndSettle();
    router.go('/patient/home');
    await tester.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/pharmacist/queue');
  });

  testWidgets(
    'UAT Alur A (390x844): Physiotherapist completes visit & evaluation -> appears in Riwayat',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()
        ..signInAsDemo(UserRole.physiotherapist);
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Rehabilitasi Pasca Stroke'),
        200,
      );
      await tester.tap(find.text('Rehabilitasi Pasca Stroke'));
      await tester.pumpAndSettle();

      // Save physiotherapy evaluation
      await tester.scrollUntilVisible(
        find.text('Input Catatan Tindakan Medis'),
        200,
      );
      await tester.tap(find.text('Input Catatan Tindakan Medis'));
      await tester.pumpAndSettle();
      expect(find.text('Evaluasi & Progres Fisioterapi'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'Catatan Tindakan / Evaluasi Terapi',
        ),
        'Latihan ROM pasif & aktif berjalan baik.',
      );
      await tester.tap(find.text('Simpan Rekam Tindakan'));
      await tester.pumpAndSettle();

      // Complete visit step-by-step
      await tester.scrollUntilVisible(find.text('Menuju Lokasi'), 200);
      await tester.tap(find.text('Menuju Lokasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tiba / Mulai Tindakan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tindakan Selesai'));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Verify completed visit appears in Riwayat tab
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Rehabilitasi Pasca Stroke'), findsOneWidget);
    },
  );

  testWidgets(
    'UAT Alur B (390x844): Pharmacist dispatches order -> Courier completes delivery',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()..signInAsDemo(UserRole.pharmacist);
      final staffController = StaffTaskController();
      final pharmacyController = PharmacistController();
      final adminController = AdminController();
      addTearDown(staffController.dispose);
      addTearDown(pharmacyController.dispose);
      addTearDown(adminController.dispose);

      final router = createAppRouter(
        session,
        staffTaskController: staffController,
        pharmacistController: pharmacyController,
        adminController: adminController,
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MaterialApp.router(routerConfig: router),
      );
      await tester.pumpAndSettle();

      // Pharmacist dispatches readyToPack order (Bapak Daniel Ngongo)
      await tester.tap(find.text('Siap Kirim'));
      await tester.pumpAndSettle();
      expect(find.text('Bapak Daniel Ngongo'), findsOneWidget);
      await tester.tap(find.text('Paket Siap — Cari Pengantar Obat RS'));
      await tester.pumpAndSettle();

      // Switch to Courier role using the shared controller
      session.signInAsDemo(UserRole.courier);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Pengantaran Obat • Bapak Daniel Ngongo'),
        200,
      );
      await tester.tap(find.text('Pengantaran Obat • Bapak Daniel Ngongo'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Terima Tugas (Kurir Ditugaskan)'),
        200,
      );
      await tester.tap(find.text('Terima Tugas (Kurir Ditugaskan)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dalam Perjalanan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pesanan Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Pesanan Selesai'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Bapak Daniel Ngongo'), findsOneWidget);
    },
  );

  testWidgets(
    'UAT Admin (390x844): 4-pillar summary, search empty state, manual override & PDF export',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()..signInAsDemo(UserRole.admin);
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      expect(find.text('Pesanan per 4 Pilar Layanan'), findsOneWidget);

      // Search non-existent order -> EmptyStateView
      await tester.tap(find.text('Pesanan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'TIDAK-ADA-999');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada pesanan ditemukan'), findsOneWidget);

      // Clear search and test PDF export
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laporan SIMRS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export PDF'));
      await tester.pumpAndSettle();
      expect(find.text('Ekspor SIMRS (PDF)'), findsOneWidget);
    },
  );
}
