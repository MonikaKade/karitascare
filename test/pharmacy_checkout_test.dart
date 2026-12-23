import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/service_checkout.dart';
import 'package:karitascare/features/patient/presentation/pharmacy_summary.dart';
import 'package:latlong2/latlong.dart';

void main() {
  for (final package in [
    for (final key in patientCategories.keys)
      demoPackages.firstWhere(
        (p) => p.category == key && (key != 'keperawatan' || p.id == 'wound'),
      ),
  ]) {
    testWidgets('Checkout non-demo ${package.category} • ${package.name}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      var submitted = 0;
      var method = 'cod';
      final pharmacy = package.isPharmacy;
      final total = pharmacy ? 25000 : package.price!;
      Future<void> show(Size size, bool busy) async {
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: TextScaler.linear(1.3),
              ),
              child: StatefulBuilder(
                builder: (context, update) => ServiceCheckout(
                  summary: pharmacy
                      ? PharmacySummary(
                          selection: PharmacySelection.request(const [
                            PharmacyLine(
                              'Item A',
                              'strip',
                              2,
                              price: 8000,
                              subtotal: 16000,
                            ),
                          ]),
                          shipping: 9000,
                          discount: 0,
                        )
                      : null,
                  package: package,
                  scheduled: DateTime.utc(2026, 12, 16, 17, 5),
                  shipping: pharmacy ? 9000 : 0,
                  discount: 0,
                  serviceTotal: pharmacy ? null : total,
                  method: method,
                  onMethod: (v) => update(() => method = v),
                  address: const PatientAddress('Rumah', 'Jalan Karitas', 0, 0),
                  hospital: const LatLng(-9, 119),
                  document: null,
                  notes: '',
                  demo: false,
                  busy: busy,
                  onSubmit: () => submitted++,
                ),
              ),
            ),
          ),
        );
        if (!busy) await tester.pumpAndSettle();
      }

      await show(const Size(320, 640), false);
      final action = find.text('Buat Pesanan');
      final initial = tester.getCenter(action);
      expect(find.text('Ringkasan Checkout'), findsOneWidget);
      expect(find.text('Konfirmasi Pesanan'), findsOneWidget);
      Future<void> reveal(Finder target) async {
        await tester.scrollUntilVisible(
          target,
          110,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
      }

      await reveal(find.text(package.name));
      expect(find.text(package.name), findsOneWidget);
      expect(find.text(rupiah(total)), findsWidgets);
      if (!pharmacy) {
        expect(find.text('17 Desember 2026 • 01.05 WITA'), findsOneWidget);
      }
      await reveal(
        find.text(pharmacy ? 'Alamat Pengiriman' : 'Lokasi Kunjungan'),
      );
      Finder card(String key) => find.byKey(ValueKey('payment-$key'));
      Finder check(String key) => find.descendant(
        of: card(key),
        matching: find.byIcon(Icons.check_rounded),
      );
      await reveal(card('cod'));
      expect(check('cod'), findsOneWidget);
      for (final key in ['qris', 'cod']) {
        await reveal(card(key));
        await tester.tap(card(key));
        await tester.pumpAndSettle();
        expect(method, key);
        expect(check(key), findsOneWidget);
        expect(check(key == 'cod' ? 'qris' : 'cod'), findsNothing);
      }
      await reveal(find.text('Rincian Pembayaran'));
      final paymentDetails = find.ancestor(
        of: find.text('Rincian Pembayaran'),
        matching: find.byType(ExpansionTile),
      );
      expect(
        find.descendant(of: paymentDetails, matching: find.text('Ongkir')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: paymentDetails,
          matching: find.text(pharmacy ? 'Estimasi total' : 'Total pembayaran'),
        ),
        findsOneWidget,
      );
      final amountInDetails = find.descendant(
        of: paymentDetails,
        matching: find.text(rupiah(total)),
      );
      if (pharmacy) {
        expect(amountInDetails, findsAtLeastNWidgets(1));
      } else {
        expect(amountInDetails, findsNWidgets(2));
      }
      expect(tester.getCenter(action), initial);
      await tester.tap(action);
      expect(submitted, 1);
      await show(const Size(1100, 850), true);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
