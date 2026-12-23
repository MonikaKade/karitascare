import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/main.dart';
import 'package:karitascare/firebase_options.dart';
import 'package:karitascare/core/config/app_config.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/admin/domain/admin_models.dart';
import 'package:karitascare/features/staff/domain/staff_models.dart';

void main() {
  test('SIMRS CSV and PDF exports include required SIMRS fields', () async {
    final controller = AdminController();
    final row = AdminOrder(
      bookingId: 'booking-1',
      bookingNumber: 'KHC-20261212-001',
      patientName: 'Pasien Uji',
      noRmRs: 'RM-001',
      categoryId: 'lab',
      categoryName: 'Home Lab',
      packageName: 'Pengambilan Sampel',
      simrsServiceCode: 'SIMRS-LAB-001',
      scheduledAt: DateTime(2026, 12, 12, 9, 30),
      status: AdminOrderStatus.completed,
      isPrescriptionVerified: true,
      paymentMethod: PaymentMethod.qris,
      paymentStatus: PaymentStatus.paid,
      grandTotal: 250000,
      clinicalSummary: 'Hasil lab tersedia',
      icdNotes: 'Z00.0',
      isExportedToSimrs: false,
    );

    final csv = controller.generateCsvExport([row]);
    expect(csv, contains('no_rm_rs'));
    expect(csv, contains('service_code'));
    expect(csv, contains('icd_notes'));
    expect(csv, contains('is_exported_to_simrs'));
    expect(csv, contains('RM-001'));
    expect(csv, contains('SIMRS-LAB-001'));
    expect(csv, contains('Z00.0'));
    expect(csv, contains('false'));

    final pdf = await controller.generatePdfExport([row]);
    expect(pdf.isNotEmpty, isTrue);
  });
  test('Firebase Web config uses the existing KaritasCare project', () {
    expect(DefaultFirebaseOptions.web.projectId, 'karitascare');
    expect(
      DefaultFirebaseOptions.web.appId,
      '1:1051599786265:web:dd47789e5ee9e08bc83588',
    );
  });
  test('AppConfig exposes emulator and live environment separation', () {
    const emulator = AppConfig(
      flavor: AppFlavor.dev,
      useFirebaseEmulator: true,
    );
    const live = AppConfig(flavor: AppFlavor.prod, useFirebaseEmulator: false);
    expect(emulator.firebaseEnvironmentName, 'emulator');
    expect(live.firebaseEnvironmentName, 'live');
  });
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

  test('AuthSessionNotifier accepts exactly the six internal roles', () {
    expect(AuthSessionNotifier.isInternalRole(UserRole.admin), isTrue);
    expect(AuthSessionNotifier.isInternalRole(UserRole.nurse), isTrue);
    expect(
      AuthSessionNotifier.isInternalRole(UserRole.physiotherapist),
      isTrue,
    );
    expect(AuthSessionNotifier.isInternalRole(UserRole.labAnalyst), isTrue);
    expect(AuthSessionNotifier.isInternalRole(UserRole.pharmacist), isTrue);
    expect(AuthSessionNotifier.isInternalRole(UserRole.courier), isTrue);
    expect(AuthSessionNotifier.isInternalRole(UserRole.patient), isFalse);
  });

  test('AuthSessionNotifier logout clears a demo session', () async {
    final session = AuthSessionNotifier()..signInAsDemo(UserRole.nurse);
    expect(session.isAuthenticated, isTrue);
    await session.signOut();
    expect(session.currentUser, isNull);
    expect(session.isAuthenticated, isFalse);
    session.dispose();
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
    expect(find.text('Sampel Diambil & Diproses di Lab RS'), findsOneWidget);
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

    // Tap checkmark to change status from Mencari Pengantar RS -> Kurir Ditugaskan
    await tester.tap(find.byTooltip('Terima Tugas (Kurir Ditugaskan)').first);
    await tester.pumpAndSettle();
    expect(find.text('Kurir Ditugaskan'), findsOneWidget);

    await tester.tap(find.text('Pengantaran Obat • Ibu Martha Bili'));
    await tester.pumpAndSettle();

    // Single sequential bottom button: Dalam Perjalanan -> COD -> Pesanan Selesai
    await tester.scrollUntilVisible(find.text('Dalam Perjalanan'), 200);
    expect(find.text('Konfirmasi Terima Tunai (COD)'), findsNothing);
    await tester.tap(find.text('Dalam Perjalanan'));
    await tester.pumpAndSettle();

    expect(find.text('Konfirmasi Terima Tunai (COD)'), findsOneWidget);
    await tester.tap(find.text('Konfirmasi Terima Tunai (COD)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sudah Diterima'));
    await tester.pumpAndSettle();

    expect(find.text('Pesanan Selesai'), findsOneWidget);
    await tester.tap(find.text('Pesanan Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Pesanan Selesai'), findsNothing);
    expect(find.text('Obat Diterima'), findsOneWidget);
  });

  testWidgets(
    'Admin can verify prescription & QRIS, edit settings, export SIMRS, and sign out',
    (tester) async {
      final session = AuthSessionNotifier()..signInAsDemo(UserRole.admin);
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      expect(find.text('Dashboard Admin'), findsOneWidget);
      expect(find.text('Ringkasan Operasional'), findsOneWidget);

      // Open verification item from Dashboard
      await tester.scrollUntilVisible(
        find.text('Perawatan Luka • Ibu Maria Lende'),
        200,
      );
      await tester.tap(find.text('Perawatan Luka • Ibu Maria Lende'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Setujui Dokumen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi Pembayaran QRIS Lunas'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi Pembayaran QRIS Lunas'), findsNothing);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Kelola Data -> Tarif Ongkir/Km
      await tester.tap(find.text('Kelola Data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tarif Ongkir/Km & Radius Layanan'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tarif Ongkir Farmasi per Km (Rp)'),
        '3500',
      );
      tester.testTextInput.hide();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Simpan Pengaturan Sistem'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan Pengaturan Sistem'));
      await tester.pumpAndSettle();
      expect(find.text('Pengaturan sistem berhasil disimpan.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Laporan SIMRS and export CSV
      await tester.tap(find.text('Laporan SIMRS'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export CSV'));
      await tester.pumpAndSettle();
      expect(find.text('Ekspor SIMRS (CSV) Berhasil'), findsOneWidget);
      await tester.tap(find.text('Tutup'));
      await tester.pumpAndSettle();

      // Return to Dashboard and sign out
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Keluar'));
      await tester.pumpAndSettle();
      expect(find.text('Masuk ke KaritasCare'), findsOneWidget);
    },
  );
}
