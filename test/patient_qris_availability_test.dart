import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/patient/presentation/service_checkout.dart';

void main() {
  testWidgets('QRIS unavailable is disabled while COD stays selectable', (
    tester,
  ) async {
    final selected = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CheckoutPaymentCards(
            method: 'cod',
            qrisAvailable: false,
            onChanged: selected.add,
          ),
        ),
      ),
    );

    await tester.tap(find.text('QRIS RS Karitas Weetabula'));
    await tester.pump();
    expect(selected, isEmpty);
    expect(
      find.text('QRIS belum tersedia'),
      findsOneWidget,
    );

    await tester.tap(find.text('Tunai di Tempat (COD)'));
    await tester.pump();
    expect(selected, ['cod']);
  });

  testWidgets('COD and configured QRIS can be selected in either direction', (
    tester,
  ) async {
    var method = 'cod';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CheckoutPaymentCards(
              method: method,
              qrisAvailable: true,
              onChanged: (value) => update(() => method = value),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('QRIS RS Karitas Weetabula'));
    await tester.pumpAndSettle();
    expect(method, 'qris');

    await tester.tap(find.text('Tunai di Tempat (COD)'));
    await tester.pumpAndSettle();
    expect(method, 'cod');
  });
}
