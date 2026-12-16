import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/features/patient/presentation/patient_navigation.dart';
import 'package:karitascare/features/patient/presentation/patient_notifications.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Navigasi dan notifikasi pada lebar $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final taps = <String>[];
      Future<void> show(Widget body) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 720),
                textScaler: TextScaler.linear(width == 320 ? 2 : 1),
              ),
              child: Scaffold(
                bottomNavigationBar: PatientNavigation(
                  onOrders: () => taps.add('orders'),
                  onProfile: () => taps.add('profile'),
                ),
                body: body,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      await show(
        DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const PatientOrderTabs(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    PatientNotificationCard(
                      message: 'Pembaruan pesanan: Menunggu verifikasi',
                      onTap: () => taps.add('detail'),
                    ),
                    const PatientNotificationCard(
                      message: 'Tagihan farmasi demo tersedia',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(
        DefaultTabController.of(
          tester.element(find.byType(PatientOrderTabs)),
        ).index,
        1,
      );
      await tester.tap(find.text('Pesanan'));
      await tester.tap(find.text('Profil'));
      await tester.tap(find.textContaining('Pembaruan pesanan'));
      expect(taps, ['orders', 'profile', 'detail']);
      expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
      for (final demo in [true, false]) {
        await show(
          ListView(
            padding: const EdgeInsets.all(16),
            children: [EmptyPatientNotifications(demo: demo)],
          ),
        );
        expect(
          find.text(
            demo ? 'Belum ada notifikasi' : 'Belum ada notifikasi baru',
          ),
          findsOneWidget,
        );
      }
    });
  }
}
