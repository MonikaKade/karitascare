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
      await show(
        ListView(
          padding: const EdgeInsets.all(16),
          children: const [EmptyPatientNotifications()],
        ),
      );
      expect(find.text('Belum ada notifikasi baru'), findsOneWidget);
      expect(
        find.textContaining('tidak tersimpan sebagai riwayat'),
        findsOneWidget,
      );
      expect(find.textContaining('Backend'), findsNothing);
      expect(find.textContaining('Registrasi token'), findsNothing);
    });
  }

  test('notifikasi masuk tercatat sementara per booking dan dideduplikasi', () {
    final inbox = PatientNotificationInbox('patient-a');
    addTearDown(inbox.dispose);

    expect(
      inbox.add(
        recipientUid: 'patient-a',
        bookingId: 'booking-1',
        message: 'Petugas telah ditugaskan',
      ),
      isTrue,
    );
    expect(inbox.notices.value, {'booking-1': 'Petugas telah ditugaskan'});

    expect(
      inbox.add(
        recipientUid: 'patient-a',
        bookingId: 'booking-1',
        message: 'Petugas sedang dalam perjalanan',
      ),
      isTrue,
    );
    expect(inbox.notices.value.length, 1);
    expect(inbox.notices.value['booking-1'], 'Petugas sedang dalam perjalanan');
  });

  test('inbox menolak payload untuk pasien lain dan ID booking tidak aman', () {
    final inbox = PatientNotificationInbox('patient-a');
    addTearDown(inbox.dispose);

    expect(
      inbox.add(
        recipientUid: 'patient-b',
        bookingId: 'booking-1',
        message: 'Pesanan berubah',
      ),
      isFalse,
    );
    expect(
      inbox.add(
        recipientUid: 'patient-a',
        bookingId: '../booking-1',
        message: 'Pesanan berubah',
      ),
      isFalse,
    );
    expect(inbox.notices.value, isEmpty);
  });
}
