import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/features/patient/presentation/patient_portal.dart';
import 'package:karitascare/features/patient/presentation/patient_profile_content.dart';

void main() {
  Future<void> tap(WidgetTester tester, String label) async {
    final target = find.text(label).first;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  for (final width in [390.0, 320.0]) {
    testWidgets('Profil non-demo pada lebar $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final actions = <String>[];
      const name = 'Nama Pasien Pengujian Profil';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 844),
              textScaler: TextScaler.linear(width == 320 ? 2 : 1),
            ),
            child: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  PatientProfileContent(
                    name: name,
                    phone: '081234567890',
                    gender: 'Perempuan',
                    rm: width == 320 ? '   ' : '0012345',
                    birth: DateTime(1984, 8, 7),
                    demo: false,
                    emailVerified: false,
                    onEdit: () => actions.add('edit'),
                    onAddresses: () => actions.add('address'),
                    onRecords: () => actions.add('records'),
                    onNotifications: () => actions.add('notifications'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final text in [
        name,
        'NP',
        '081234567890',
        'Perempuan',
        'Email belum diverifikasi',
        '7 Agustus 1984',
        width == 320 ? 'Belum terdaftar' : '0012345',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('demo'), findsNothing);
      for (final label in [
        'Edit Profil',
        'Alamat tersimpan',
        'Rekam Medis & Hasil Lab',
        'Notifikasi',
      ]) {
        await tap(tester, label);
      }
      expect(actions, ['edit', 'address', 'records', 'notifications']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Edit profil demo mempertahankan validasi dan menampilkan perubahan',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: PatientPortal(
            session: const UserSession(
              uid: 'demo-patient',
              fullName: 'Uji',
              role: UserRole.patient,
            ),
            onSignOut: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, 'Profil');
      expect(find.text('U'), findsOneWidget);
      await tap(tester, 'Edit profil demo');
      await tap(tester, 'Simpan profil');
      expect(find.text('Nomor HP tidak valid'), findsOneWidget);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Nama Uji');
      await tester.enterText(fields.at(1), '081234567890');
      await tester.enterText(fields.at(2), '001234');
      await tap(tester, 'Simpan profil');
      expect(find.text('NU'), findsOneWidget);
      expect(find.text('No. RM RS: 001234'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
