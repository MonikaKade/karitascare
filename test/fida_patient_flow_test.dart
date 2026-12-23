import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/patient_portal.dart';
import 'package:karitascare/features/patient/presentation/pharmacy_summary.dart';
import 'package:karitascare/core/config/app_config.dart';

void main() {
  test('catalog, distance, shipping, voucher and finished status rules', () {
    expect(demoPackages.length, 16);
    expect(
      demoPharmacyCatalog.where((i) => i.packageId == 'otc').isNotEmpty,
      isTrue,
    );
    expect(
      demoPharmacyCatalog.where((i) => i.packageId == 'prb').isNotEmpty,
      isTrue,
    );
    expect(
      demoPharmacyCatalog.where((i) => i.packageId == 'general').isNotEmpty,
      isTrue,
    );
    expect(demoPharmacyCatalog.every((i) => i.price > 0), isTrue);
    expect(
      demoPackages
          .where((p) => p.category == 'fisioterapi')
          .every((p) => p.needsDocument),
      isTrue,
    );
    expect(
      demoPackages.singleWhere((p) => p.id == 'lab').needsDocument,
      isTrue,
    );
    expect(distanceKm(-9.4, 119.2, -9.4, 119.2), 0);
    expect(distanceKm(0, 0, 0, 1), closeTo(111.19, 0.1));
    expect(shippingCost(2.01, 3000), 9000);
    expect(demoDiscount(99999, true), 0);
    expect(demoDiscount(100000, true), 5000);
    expect(demoDiscount(100000, false), 0);
    expect(isFinished('completed'), isTrue);
    expect(isFinished('assigned'), isFalse);
  });
  testWidgets('Patient catalog and pharmacy demo checkout at 390x844', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PatientPortal(
          session: const UserSession(
            uid: 'demo-patient',
            fullName: 'Demo Pasien',
            role: UserRole.patient,
          ),
          onSignOut: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tapVisible(String label) async {
      final finder = find.text(label);
      await tester.scrollUntilVisible(
        finder,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(finder.first);
      await tester.pumpAndSettle();
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    await tapVisible('Home Farmasi');
    await tapVisible('Pembelian Obat & Alkes OTC');
    await tester.enterText(
      find.byType(TextFormField).first,
      'Alat kesehatan contoh',
    );
    await tapVisible('Lanjut ke checkout');
    expect(find.text('Ringkasan Checkout'), findsOneWidget);
    expect(find.text(pendingPharmacyPrice), findsOneWidget);
    await tapVisible('Buat Pesanan');
    await tapVisible('OK');
    await tapVisible('Pesanan');
    await tapVisible('Pembelian Obat & Alkes OTC');
    expect(find.text('Status: Menunggu harga farmasi'), findsOneWidget);
    await tapVisible('Simulasi tagihan farmasi');
    await tester.enterText(find.byType(TextFormField), '42000');
    await tapVisible('Konfirmasi tagihan');
    await tapVisible('Pilih pembayaran demo');
    await tapVisible('Konfirmasi simulasi');
    await tester.drag(find.byType(ListView).last, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.text('Status: Mencari petugas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('OTC mengalir dari pemilih ke checkout dan QRIS/COD', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PatientPortal(
          session: const UserSession(
            uid: 'demo-patient',
            fullName: 'Demo Pasien',
            role: UserRole.patient,
          ),
          onSignOut: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.scrollUntilVisible(
        finder.first,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    final otc = demoPackages.firstWhere((p) => p.isOtc);
    final item = pharmacyItemsForPackage(otc).first;
    await tap(find.text('Home Farmasi'));
    await tap(find.text(otc.name));
    await tap(find.byTooltip('Tambah ${item.name}'));
    await tap(find.byTooltip('Tambah ${item.name}'));
    await tap(find.text('Lanjut ke checkout'));
    final config = AppConfig.current;
    final shipping = shippingCost(
      distanceKm(
        config.hospitalLatitude,
        config.hospitalLongitude,
        config.hospitalLatitude + .01,
        config.hospitalLongitude,
      ),
      config.defaultPharmacyRatePerKm,
    );
    final total = rupiah(item.price * 2 + shipping);
    expect(find.text(item.name), findsOneWidget);
    expect(find.text('× 2'), findsOneWidget);
    expect(find.text('${rupiah(item.price)} / ${item.unit}'), findsOneWidget);
    expect(find.text(rupiah(item.price * 2)), findsOneWidget);
    expect(find.text(total), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Subtotal obat'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(rupiah(item.price * 2)), findsWidgets);
    expect(find.text(total), findsNWidgets(2));
    await tester.tap(find.text('Buat Pesanan'));
    await tester.pumpAndSettle();
    await tap(find.text('OK'));
    await tap(find.text('Pesanan'));
    await tap(find.text(otc.name));
    await tap(find.text('Simulasi tagihan farmasi'));
    await tap(find.text('Pilih pembayaran demo'));
    expect(find.text('Nominal: $total'), findsOneWidget);
    await tap(find.text('QRIS RS Karitas Weetabula'));
    expect(find.text('Nominal: $total'), findsOneWidget);
  });

  testWidgets('Resep menunggu verifikasi dan tagihan memakai total backend', (
    tester,
  ) async {
    final package = demoPackages.firstWhere(
      (p) => p.isPharmacy && p.needsDocument,
    );
    final items = pharmacyItemsForPackage(package);
    final selection = PharmacySelection(package, {
      items.first.id: 2,
      items.last.id: 1,
    }, '');
    expect(selection.subtotal, items.first.price * 2 + items.last.price);
    expect(selection.estimatedSubtotal, selection.subtotal);
    Future<void> show(Widget summary) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: summary)),
      ),
    );
    await show(
      PharmacySummary(selection: selection, shipping: 5000, discount: 0),
    );
    expect(
      find.text(rupiah(selection.estimatedSubtotal! + 5000)),
      findsOneWidget,
    );
    expect(find.text('Rp 0'), findsNothing);
    await show(
      PharmacySummary.verified(
        pricing: const {
          'service_subtotal': 40000,
          'delivery_fee': 5000,
          'discount_amount': 2500,
          'grand_total': 42500,
        },
      ),
    );
    expect(find.text('Diskon'), findsOneWidget);
    expect(find.text('Rp 42.500'), findsOneWidget);
  });

  testWidgets(
    'General pharmacy skips detail page, hides notes, supports search & qty stepper',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          home: PatientPortal(
            session: const UserSession(
              uid: 'demo-patient',
              fullName: 'Demo Pasien',
              role: UserRole.patient,
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Home Farmasi'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.text('Pengiriman Obat Pasien Umum/Asuransi/Perusahaan'),
      );
      await tester.pumpAndSettle();

      // Directly on Form Booking, without Keluhan / catatan box
      expect(find.text('Form Booking'), findsOneWidget);
      expect(find.text('Keluhan / catatan'), findsNothing);

      // Search for Azithromycin 500 mg
      await tester.scrollUntilVisible(
        find.byType(TextField).first,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField).first, 'Azithromycin');
      await tester.pumpAndSettle();
      expect(find.text('Azithromycin 500 mg'), findsOneWidget);
      expect(find.text('Amoxicillin 500 mg'), findsNothing);

      // Increment & decrement stepper
      await tester.tap(find.byTooltip('Tambah Azithromycin 500 mg'));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      expect(find.byTooltip('Kurangi Azithromycin 500 mg'), findsOneWidget);

      await tester.tap(find.byTooltip('Tambah Azithromycin 500 mg'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byTooltip('Kurangi Azithromycin 500 mg'));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
