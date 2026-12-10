import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/patient_portal.dart';

void main() {
  test('catalog, distance, shipping, voucher and finished status rules', () {
    expect(demoPackages.length, 16);
    expect(demoPackages.where((p) => p.category == 'fisioterapi').every((p) => p.needsDocument), isTrue);
    expect(demoPackages.singleWhere((p) => p.id == 'lab').needsDocument, isTrue);
    expect(distanceKm(-9.4, 119.2, -9.4, 119.2), 0);
    expect(distanceKm(0, 0, 0, 1), closeTo(111.19, 0.1));
    expect(shippingCost(2.01, 3000), 9000);
    expect(demoDiscount(99999, true), 0);
    expect(demoDiscount(100000, true), 5000);
    expect(demoDiscount(100000, false), 0);
    expect(isFinished('completed'), isTrue);
    expect(isFinished('assigned'), isFalse);
  });
  testWidgets('Patient catalog and pharmacy demo checkout at 390x844', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: PatientPortal(
      session: const UserSession(uid: 'demo-patient', fullName: 'Demo Pasien', role: UserRole.patient),
      onSignOut: () {},
    )));
    await tester.pumpAndSettle();
    Future<void> tapVisible(String label) async {
      final finder = find.text(label);
      if (finder.evaluate().isEmpty) await tester.scrollUntilVisible(finder, 160, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder.first);
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }
    await tapVisible('Home Farmasi');
    await tapVisible('Pembelian Obat & Alkes OTC');
    await tapVisible('Pesan Sekarang');
    await tester.enterText(find.byType(TextFormField).first, 'Alat kesehatan contoh');
    await tapVisible('Lanjut ke checkout');
    expect(find.text('Ringkasan Checkout'), findsOneWidget);
    await tapVisible('Kirim permintaan demo');
    await tapVisible('OK');
    await tapVisible('Pesanan');
    await tapVisible('Pembelian Obat & Alkes OTC');
    expect(find.text('Status: Menunggu harga farmasi'), findsOneWidget);
    await tapVisible('Simulasi tagihan farmasi');
    await tapVisible('Pilih pembayaran demo');
    await tapVisible('Konfirmasi simulasi');
    await tester.drag(find.byType(ListView).last, const Offset(0, 900));
    await tester.pumpAndSettle();
    expect(find.text('Status: Mencari petugas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
