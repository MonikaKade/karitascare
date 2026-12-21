import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/pharmacy_summary.dart';

void main() {
  const pricing = {
    'service_subtotal': 47000,
    'delivery_fee': 8000,
    'discount_amount': 3000,
    'grand_total': 52000,
  };

  Widget page(Widget summary) => MaterialApp(
    theme: AppTheme.lightTheme,
    home: Scaffold(body: SingleChildScrollView(child: summary)),
  );

  testWidgets(
    'Checkout OTC mempertahankan harga, jumlah dan ongkir dari booking',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const package = PatientPackage(
        'firebase-otc',
        'farmasi',
        'OTC',
        '',
        '',
        null,
      );
      final items = pharmacyItemsForPackage(package);
      final first = items.first;
      final second = items.last;
      final cart = <String, PharmacyLine>{
        first.id: PharmacyLine.fromSelection(first, 1),
        second.id: PharmacyLine.fromSelection(second, 1),
      };
      cart[first.id] = PharmacyLine.fromSelection(first, 3);
      final selection = PharmacySelection.request(cart.values);
      cart.clear();
      final subtotal = first.price * 3 + second.price;
      final shipping = shippingCost(2.4, 3000);
      await tester.pumpWidget(
        page(
          PharmacySummary(
            selection: selection,
            shipping: shipping,
            discount: 0,
          ),
        ),
      );
      expect(find.text(first.name), findsOneWidget);
      expect(find.textContaining('3 × ${rupiah(first.price)}'), findsOneWidget);
      expect(find.text(second.name), findsOneWidget);
      expect(find.text(rupiah(subtotal)), findsOneWidget);
      expect(find.text(rupiah(subtotal + shipping)), findsOneWidget);
      expect(find.text(pendingPharmacyPrice), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Item katalog dengan resep tetap menampilkan estimasi harga', (
    tester,
  ) async {
    final selection = PharmacySelection.request([
      const PharmacyLine(
        'Item resep',
        'strip',
        2,
        price: 12000,
        subtotal: 24000,
      ),
    ], requiresReview: true);
    await tester.pumpWidget(
      page(PharmacySummary(selection: selection, shipping: 8000, discount: 0)),
    );
    expect(find.text(pendingPharmacyPrice), findsNothing);
    expect(find.text('Rp 32.000'), findsOneWidget);
  });

  testWidgets('Catatan pasien tidak menyembunyikan estimasi item katalog', (
    tester,
  ) async {
    final selection = PharmacySelection.request([
      const PharmacyLine(
        'Item katalog',
        'strip',
        2,
        price: 12000,
        subtotal: 24000,
      ),
    ], requiresReview: true);
    await tester.pumpWidget(
      page(
        PharmacySummary(selection: selection, shipping: 8000, discount: 2000),
      ),
    );
    expect(find.text('Rp 30.000'), findsOneWidget);
    expect(find.text(pendingPharmacyPrice), findsNothing);
  });

  testWidgets('Item tanpa harga tidak menghasilkan estimasi total', (
    tester,
  ) async {
    final selection = PharmacySelection.request([
      const PharmacyLine('Item resep', 'strip', 2),
    ], requiresReview: true);
    await tester.pumpWidget(
      page(PharmacySummary(selection: selection, shipping: 8000, discount: 0)),
    );
    expect(find.text(pendingPharmacyPrice), findsOneWidget);
    expect(find.text('Rp 8.000'), findsOneWidget);
    expect(find.text('Rp 0'), findsNothing);
  });

  testWidgets(
    'Permintaan sebelum verifikasi tidak menagih harga katalog atau ongkir saja',
    (tester) async {
      await tester.pumpWidget(
        page(
          PharmacySummary(
            selection: PharmacySelection.request([
              const PharmacyLine('Item A', 'strip', 2),
            ]),
            shipping: 8000,
            discount: 0,
          ),
        ),
      );
      expect(find.text('Item A'), findsOneWidget);
      expect(find.text('2 strip'), findsOneWidget);
      expect(find.text('Rp 8.000'), findsOneWidget);
      expect(find.text(pendingPharmacyPrice), findsOneWidget);
      expect(find.text('Rp 0'), findsNothing);
      expect(find.text('Estimasi total pembayaran'), findsNothing);
    },
  );

  testWidgets(
    'Tagihan memakai pharmacy_items dan pricing sesuai kontrak Firestore',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        page(
          VerifiedPharmacyBill(
            pricing: pricing,
            items: Stream.value([
              {
                'item_name': 'Item A',
                'quantity': 2,
                'unit': 'strip',
                'unit_price': 12500,
                'subtotal': 25000,
              },
              {
                'item_name': 'Item B',
                'quantity': 1,
                'unit': 'botol',
                'unit_price': 22000.0,
                'subtotal': 22000,
              },
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final value in [
        'Item A',
        '2 × Rp 12.500 / strip',
        'Rp 25.000',
        'Item B',
        '1 × Rp 22.000 / botol',
        'Rp 22.000',
        'Rp 47.000',
        'Rp 8.000',
        '− Rp 3.000',
        'Rp 52.000',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Rincian kosong tidak mengganti total server dengan nol', (
    tester,
  ) async {
    await tester.pumpWidget(
      page(VerifiedPharmacyBill(pricing: pricing, items: Stream.value([]))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rincian obat belum tersedia.'), findsOneWidget);
    expect(find.text('Rp 52.000'), findsOneWidget);
    expect(find.text('Rp 0'), findsNothing);
  });
}
