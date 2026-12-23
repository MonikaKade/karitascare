import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/admin/presentation/admin_settings_screen.dart';

void main() {
  testWidgets('QRIS starts unconfigured without a sample image', (
    tester,
  ) async {
    final controller = AdminController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: AdminSettingsScreen(controller: controller)),
    );

    expect(
      find.text(
        'QRIS belum dikonfigurasi. Pembayaran QRIS pasien belum tersedia.',
      ),
      findsOneWidget,
    );
    expect(find.text('Pilih gambar QRIS (PNG/JPG)'), findsOneWidget);
    expect(controller.settings.hospitalQrisImageUrl, isEmpty);
  });
}
