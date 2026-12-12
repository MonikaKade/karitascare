import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/admin/presentation/admin_reports_screen.dart';

void main() {
  Future<void> openPdfAndPrint(
    WidgetTester tester,
    AdminController controller,
    PdfPrintCallback printPdf,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AdminReportsScreen(controller: controller, printPdf: printPdf),
      ),
    );
    await tester.tap(find.text('Export PDF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buka / Cetak PDF'));
    await tester.pumpAndSettle();
  }

  testWidgets('PDF marks completed rows only after printing succeeds', (
    tester,
  ) async {
    final controller = AdminController();
    var called = false;

    await openPdfAndPrint(tester, controller, ({
      required name,
      required onLayout,
    }) async {
      called = true;
      expect(controller.findOrderById('adm-ord-3')?.isExportedToSimrs, isFalse);
      return true;
    });

    expect(called, isTrue);
    expect(controller.findOrderById('adm-ord-3')?.isExportedToSimrs, isTrue);
    expect(controller.findOrderById('adm-ord-4')?.isExportedToSimrs, isTrue);
    expect(find.text('Ekspor SIMRS (PDF) Berhasil'), findsOneWidget);
  });

  testWidgets('PDF cancellation does not mark rows as exported', (
    tester,
  ) async {
    final controller = AdminController();

    await openPdfAndPrint(
      tester,
      controller,
      ({required name, required onLayout}) async => false,
    );

    expect(controller.findOrderById('adm-ord-3')?.isExportedToSimrs, isFalse);
    expect(controller.findOrderById('adm-ord-4')?.isExportedToSimrs, isTrue);
    expect(
      find.text('Ekspor PDF dibatalkan dan belum ditandai sebagai diekspor.'),
      findsOneWidget,
    );
  });

  testWidgets('PDF printing failure does not mark rows as exported', (
    tester,
  ) async {
    final controller = AdminController();

    await openPdfAndPrint(tester, controller, ({
      required name,
      required onLayout,
    }) async {
      throw StateError('printer unavailable');
    });

    expect(controller.findOrderById('adm-ord-3')?.isExportedToSimrs, isFalse);
    expect(controller.findOrderById('adm-ord-4')?.isExportedToSimrs, isTrue);
    expect(
      find.text('PDF gagal dicetak dan belum ditandai sebagai diekspor.'),
      findsOneWidget,
    );
  });
}
