import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/auth/user_role.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/features/patient/data/patient_home_repository.dart';
import 'package:karitascare/features/patient/presentation/patient_home_screen.dart';
import 'package:karitascare/shared/widgets/design_system.dart';

class _TestRepository implements PatientHomeRepository {
  _TestRepository(this.result);
  final Future<PatientHomeData> result;
  @override
  Future<PatientHomeData> load() => result;
}

Future<void> mountHome(WidgetTester tester, PatientHomeRepository repository,
    {Future<bool> Function(Uri)? openUri}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(theme: AppTheme.lightTheme,
    home: PatientHomeScreen(
      session: const UserSession(uid: 'demo-patient', fullName: 'Demo Pasien', role: UserRole.patient),
      onSignOut: () {}, repository: repository, isDemo: true, openUri: openUri,
    ),
  ));
}

void main() {
  testWidgets('Beranda tetap terbaca di layar sempit dengan teks 200%', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? selected;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 720), textScaler: TextScaler.linear(2)),
        child: PatientHomeScreen(
          session: const UserSession(uid: 'demo', fullName: 'Demo Pasien', role: UserRole.patient),
          repository: const DemoPatientHomeRepository(),
          onSignOut: () {},
          onProfile: () {},
          onOrders: () {},
          onCatalog: (title) => selected = title,
          isDemo: true,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    final service = find.text('Home Fisioterapi');
    await tester.scrollUntilVisible(service, 150);
    await tester.pumpAndSettle();
    await tester.tap(service);
    await tester.pumpAndSettle();
    expect(selected, 'Home Fisioterapi');
    await tester.scrollUntilVisible(find.text('Lihat status'), 150);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home demo, address selection, pillars and booking at 390x844', (tester) async {
    await mountHome(tester, const DemoPatientHomeRepository());
    await tester.pumpAndSettle();
    expect(find.text('Halo, Demo Pasien'), findsOneWidget);
    await tester.tap(find.text('Rumah (contoh)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alamat keluarga (contoh)'));
    await tester.pumpAndSettle();
    expect(find.text('Alamat keluarga (contoh)'), findsOneWidget);
    for (final title in ['Home Care Keperawatan', 'Home Fisioterapi', 'Home Farmasi', 'Home Lab', 'Pesanan Berjalan']) {
      await tester.scrollUntilVisible(find.text(title), 150);
      expect(find.text(title), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text('Menunggu verifikasi'), 150);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Emergency opens the correct phone and WhatsApp URIs', (tester) async {
    final opened = <Uri>[];
    await mountHome(tester, const DemoPatientHomeRepository(), openUri: (uri) async { opened.add(uri); return true; });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emergency 24 Jam'));
    await tester.pumpAndSettle();
    expect(find.text('0821-3271-4351'), findsOneWidget);
    await tester.tap(find.text('Telepon Langsung'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Emergency 24 Jam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chat WhatsApp Darurat'));
    await tester.pumpAndSettle();
    expect(opened.map((uri) => uri.toString()).toList(), ['tel:082199826890', 'https://wa.me/6282199826890']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Loading and empty booking states', (tester) async {
    final completer = Completer<PatientHomeData>();
    await mountHome(tester, _TestRepository(completer.future));
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(LoadingSkeleton), findsWidgets);
    completer.complete(const PatientHomeData());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Belum ada pesanan berjalan'), 150);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Unavailable data has explicit error state', (tester) async {
    await mountHome(tester, const UnavailablePatientHomeRepository());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Data pesanan belum tersedia'), 150);
    expect(find.text('Coba lagi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
