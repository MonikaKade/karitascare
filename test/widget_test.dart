import 'package:flutter/material.dart';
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

    expect(find.text('Tugas Hari Ini'), findsOneWidget);
    expect(find.text('Perawat'), findsOneWidget);
    expect(find.text('Tugas'), findsOneWidget);
    expect(find.text('Jadwal Shift'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.text('Profil'), findsOneWidget);

    // Toggle availability status
    await tester.tap(find.text('Sibuk'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Jadwal Shift'));
    await tester.pumpAndSettle();
    expect(find.text('Jadwal Shift Petugas'), findsOneWidget);
    expect(find.text('Senin'), findsOneWidget);

    await tester.tap(find.text('Riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat Kunjungan'), findsOneWidget);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Profil Petugas'), findsOneWidget);
  });

  testWidgets(
    'Nurse can open visit detail, confirm COD, advance status, and save note',
    (tester) async {
      final session = AuthSessionNotifier()..signInAsDemo(UserRole.nurse);
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perawatan Luka'));
      await tester.pumpAndSettle();

      expect(find.text('KHC-20261209-001'), findsOneWidget);
      expect(find.text('Ibu Maria Lende'), findsOneWidget);

      // Confirm COD payment
      await tester.scrollUntilVisible(
        find.text('Konfirmasi Terima Tunai (COD)'),
        200,
      );
      await tester.tap(find.text('Konfirmasi Terima Tunai (COD)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sudah Diterima'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi Terima Tunai (COD)'), findsNothing);

      // Submit Nursing Note
      await tester.tap(find.text('Input Catatan Tindakan Medis'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan Asuhan Keperawatan'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(
          TextFormField,
          'Catatan Tindakan / Evaluasi Terapi',
        ),
        'Luka dibersihkan dan ditutup kasa steril.',
      );
      await tester.tap(find.text('Simpan Rekam Tindakan'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan Tindakan Tersimpan'), findsOneWidget);

      // Advance status
      await tester.scrollUntilVisible(find.text('Menuju Lokasi'), 200);
      await tester.tap(find.text('Menuju Lokasi'));
      await tester.pumpAndSettle();
      expect(find.text('Tiba / Mulai Tindakan'), findsOneWidget);
    },
  );

  testWidgets('Lab analyst sees lab-specific upload and status labels', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.labAnalyst);
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengambilan Sampel Lab di Rumah'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Unggah Hasil Lab'), 200);
    expect(find.text('Unggah Hasil Lab'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Menuju Lokasi'), 200);
    await tester.tap(find.text('Menuju Lokasi'));
    await tester.pumpAndSettle();
    expect(
      find.text('Sampel Diambil & Diproses di Lab RS'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Pharmacist can verify prescription, add medication item, and dispatch',
    (tester) async {
      final session = AuthSessionNotifier()..signInAsDemo(UserRole.pharmacist);
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      expect(find.text('Antrean Resep Farmasi'), findsOneWidget);
      expect(find.text('Ibu Agnes Moto'), findsOneWidget);

      await tester.tap(find.text('Ibu Agnes Moto'));
      await tester.pumpAndSettle();

      expect(find.text('KHC-20261209-101'), findsOneWidget);

      await tester.tap(find.text('Tambah Obat'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama Obat/Alkes'),
        'Metformin 500mg',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Harga Satuan (Rp)'),
        '15000',
      );
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Metformin 500mg'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Konfirmasi Resep & Kirim Tagihan'),
        200,
      );
      await tester.tap(find.text('Konfirmasi Resep & Kirim Tagihan'));
      await tester.pumpAndSettle();
      expect(find.text('Menunggu Pembayaran'), findsOneWidget);

      // Navigate back and check Siap Kirim tab
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Siap Kirim'));
      await tester.pumpAndSettle();
      expect(find.text('Siap Dikemas & Kirim'), findsOneWidget);
      expect(find.text('Bapak Daniel Ngongo'), findsOneWidget);
    },
  );

  testWidgets('Courier can view delivery, confirm COD, and complete delivery', (
    tester,
  ) async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.courier);
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('Pengantaran Obat • Ibu Martha Bili'), findsOneWidget);

    await tester.tap(find.text('Pengantaran Obat • Ibu Martha Bili'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Konfirmasi Terima Tunai (COD)'),
      200,
    );
    await tester.tap(find.text('Konfirmasi Terima Tunai (COD)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sudah Diterima'));
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi Terima Tunai (COD)'), findsNothing);

    await tester.scrollUntilVisible(find.text('Dalam Perjalanan'), 200);
    await tester.tap(find.text('Dalam Perjalanan'));
    await tester.pumpAndSettle();
    expect(find.text('Obat Diterima (Selesai)'), findsOneWidget);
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
