import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/features/admin/data/admin_repository.dart';
import 'package:karitascare/features/admin/presentation/admin_shifts_screen.dart';

void main() {
  testWidgets('AdminShiftsScreen creates internal staff via dialog', (
    tester,
  ) async {
    final controller = AdminController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AdminShiftsScreen(controller: controller)),
      ),
    );

    await tester.tap(find.byTooltip('Tambah Akun Petugas'));
    await tester.pumpAndSettle();

    expect(find.text('Tambah Akun Petugas Internal'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nama Lengkap'),
      'Ns. Test UI',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'ns.test.ui@karitascare.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'Password123!',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nomor Telepon'),
      '+6281234567890',
    );

    await tester.tap(find.text('Buat Akun'));
    await tester.pumpAndSettle();

    expect(find.text('Akun petugas berhasil dibuat.'), findsOneWidget);
  });
}
