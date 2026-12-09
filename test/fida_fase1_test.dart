import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karitascare/core/auth/auth_session.dart';
import 'package:karitascare/core/config/app_config.dart';
import 'package:karitascare/core/constants/app_assets.dart';
import 'package:karitascare/core/router/app_router.dart';
import 'package:karitascare/core/theme/app_spacing.dart';
import 'package:karitascare/core/theme/app_text_styles.dart';
import 'package:karitascare/core/theme/app_theme.dart';
import 'package:karitascare/main.dart';
import 'package:karitascare/shared/widgets/design_system.dart';

void main() {
  Future<void> setMobileViewport(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  test('AppConfig & AppFlavor resolve environment settings correctly', () {
    expect(AppFlavor.fromString('dev'), AppFlavor.dev);
    expect(AppFlavor.fromString('staging'), AppFlavor.staging);
    expect(AppFlavor.fromString('prod'), AppFlavor.prod);
    expect(AppFlavor.fromString(null), AppFlavor.dev);

    expect(AppConfig.dev.isDev, isTrue);
    expect(AppConfig.prod.isProd, isTrue);
    expect(AppConfig.prod.emergencyPhone, '0821-9982-6890');
    expect(AppConfig.prod.infoPhone, '0821-3271-4351');
    expect(AppAssets.logoKaritas, 'assets/images/logo_karitas.png');
    expect(AppAssets.pillarKeperawatan, 'assets/icons/pillar_keperawatan.png');
    expect(AppAssets.pillarFisioterapi, 'assets/icons/pillar_fisioterapi.png');
    expect(AppAssets.pillarFarmasi, 'assets/icons/pillar_farmasi.png');
    expect(AppAssets.pillarLab, 'assets/icons/pillar_lab.png');
  });

  testWidgets(
    'Design system buttons, inputs, and cards render cleanly at 390x844',
    (tester) async {
      await setMobileViewport(tester);

      var primaryTapped = false;
      var secondaryTapped = false;
      var emergencyCallTapped = false;
      String? pickedImage;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return ListView(
                  padding: AppSpacing.pagePadding,
                  children: [
                    Text('Tipografi H1', style: AppTextStyles.h1),
                    const SizedBox(height: AppSpacing.sm),
                    EmergencyButton(
                      onCallPressed: () => emergencyCallTapped = true,
                      onWhatsAppPressed: () {},
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    PrimaryButton(
                      label: 'Lanjut Booking',
                      onPressed: () => primaryTapped = true,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    SecondaryButton(
                      label: 'Lihat Detail',
                      onPressed: () => secondaryTapped = true,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const CustomTextField(
                      label: 'Keluhan Pasien',
                      hint: 'Tulis keluhan Anda',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const PhoneInputField(),
                    const SizedBox(height: AppSpacing.sm),
                    DateTimePickerField(
                      label: 'Tanggal Kunjungan',
                      value: DateTime(2026, 12, 10),
                      onChanged: (_) {},
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ImageUploadBox(
                      title: 'Foto Resep Dokter',
                      isRequired: true,
                      selectedFileName: pickedImage,
                      onPickGallery: () =>
                          setState(() => pickedImage = 'resep_dokter.jpg'),
                      onRemove: () => setState(() => pickedImage = null),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const ServiceCategoryCard(
                      title: 'Home Care Keperawatan',
                      assetPath: AppAssets.pillarKeperawatan,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const ServicePackageCard(
                      packageName: 'Pasang & Lepas Kateter',
                      description: 'Tindakan medis oleh perawat RS Karitas',
                      priceLabel: 'Mulai Rp 150.000',
                      requiresPrescription: true,
                      isSelected: true,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const PromoBannerCard(
                      title: 'Promo Bulan Ini',
                      discountBadge: 'Diskon 5%',
                      promoCode: 'SEHAT5',
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const StatusBadge(
                      label: 'Menunggu',
                      tone: BadgeTone.pending,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    const LoadingSkeleton(height: 20),
                    const SizedBox(height: AppSpacing.sm),
                    const EmptyStateWidget(
                      icon: Icons.inbox_outlined,
                      title: 'Belum ada data',
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('Emergency 24 Jam'), findsOneWidget);

      await tester.tap(find.text('Telepon'));
      await tester.tap(find.text('Lanjut Booking'));
      await tester.tap(find.text('Lihat Detail'));
      await tester.pump();

      expect(emergencyCallTapped, isTrue);
      expect(primaryTapped, isTrue);
      expect(secondaryTapped, isTrue);

      final listScroll = find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Galeri'),
        200,
        scrollable: listScroll,
      );
      await tester.tap(find.text('Galeri'));
      await tester.pump();
      expect(find.text('File terpilih: resep_dokter.jpg'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Perlu resep dokter'),
        200,
        scrollable: listScroll,
      );
      expect(find.text('Perlu resep dokter'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Promo Bulan Ini'),
        200,
        scrollable: listScroll,
      );
      expect(find.text('Promo Bulan Ini'), findsOneWidget);
    },
  );

  testWidgets('Patient Email Login redirects to /patient/home', (tester) async {
    await setMobileViewport(tester);
    final session = AuthSessionNotifier()..markInitialized();
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'contoh@email.com'),
      'maria@karitas.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Masukkan kata sandi'),
      'rahasia123',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Beranda Pasien'), findsWidgets);
    expect(session.currentUser?.email, 'maria@karitas.id');
  });

  testWidgets(
    'Patient Phone OTP Login navigates to OTP verification and authenticates',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()..markInitialized();
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      await tester.tap(find.text('No. HP (OTP)'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, '081234567890'),
        '082199826890',
      );
      await tester.tap(find.text('Kirim Kode OTP'));
      await tester.pumpAndSettle();

      expect(find.text('Verifikasi OTP'), findsOneWidget);
      for (var i = 0; i < 6; i++) {
        await tester.enterText(find.byKey(Key('otp-digit-$i')), '${i + 1}');
      }
      await tester.tap(find.text('Verifikasi & Masuk'));
      await tester.pumpAndSettle();

      expect(find.text('Beranda Pasien'), findsWidgets);
    },
  );

  testWidgets(
    'Patient Registration creates session with optional no_rm_rs and redirects',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()..markInitialized();
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      final loginScroll = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Daftar akun baru'),
        150,
        scrollable: loginScroll,
      );
      await tester.tap(find.text('Daftar akun baru'));
      await tester.pumpAndSettle();

      expect(find.text('Daftar Akun Pasien'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contoh: Maria Lende'),
        'Maria Lende',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '081234567890'),
        '081234567890',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'nama@email.com'),
        'maria@email.com',
      );
      final registerScroll = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Contoh: RM-001234'),
        150,
        scrollable: registerScroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contoh: RM-001234'),
        'RM-001234',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Minimal 6 karakter'),
        150,
        scrollable: registerScroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minimal 6 karakter'),
        'password123',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Ulangi kata sandi'),
        150,
        scrollable: registerScroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi kata sandi'),
        'password123',
      );

      await tester.scrollUntilVisible(
        find.text('Daftar Sekarang'),
        150,
        scrollable: registerScroll,
      );
      await tester.tap(find.text('Daftar Sekarang'));
      await tester.pumpAndSettle();

      expect(find.text('Beranda Pasien'), findsWidgets);
      expect(session.currentUser?.fullName, 'Maria Lende');
      expect(session.currentUser?.noRmRs, 'RM-001234');
    },
  );

  testWidgets('Forgot Password screen sends email reset link confirmation', (
    tester,
  ) async {
    await setMobileViewport(tester);
    final session = AuthSessionNotifier()..markInitialized();
    await tester.pumpWidget(KaritasCareApp(authSession: session));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pumpAndSettle();

    expect(find.text('Lupa Kata Sandi'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'contoh@email.com'),
      'maria@email.com',
    );
    await tester.tap(find.text('Kirim Tautan Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Tautan Reset Terkirim'), findsOneWidget);
  });

  testWidgets('SplashScreen renders branding before auth initialization', (
    tester,
  ) async {
    await setMobileViewport(tester);
    final session = AuthSessionNotifier();
    final router = createAppRouter(session);
    addTearDown(router.dispose);

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pump();

    expect(find.text('KaritasCare'), findsOneWidget);
    expect(find.text('RS Karitas Weetabula'), findsOneWidget);

    session.markInitialized();
    await tester.pumpAndSettle();
    expect(find.text('Masuk ke KaritasCare'), findsOneWidget);
  });

  testWidgets(
    'Form validations catch empty fields, invalid formats, password mismatch, and incomplete OTP at 390x844',
    (tester) async {
      await setMobileViewport(tester);
      final session = AuthSessionNotifier()..markInitialized();
      await tester.pumpWidget(KaritasCareApp(authSession: session));
      await tester.pumpAndSettle();

      // 1. Login Email empty validation
      await tester.tap(find.widgetWithText(ElevatedButton, 'Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(find.text('Kata sandi minimal 6 karakter'), findsOneWidget);

      // 2. Login invalid email format
      await tester.enterText(
        find.widgetWithText(TextFormField, 'contoh@email.com'),
        'bukan-email',
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('Format email tidak valid'), findsOneWidget);

      // 3. Login invalid phone format -> then valid phone to test incomplete OTP
      await tester.tap(find.text('No. HP (OTP)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, '081234567890'),
        '0812',
      );
      await tester.tap(find.text('Kirim Kode OTP'));
      await tester.pumpAndSettle();
      expect(
        find.text('Masukkan nomor HP yang valid (10–15 digit)'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, '081234567890'),
        '081234567890',
      );
      await tester.tap(find.text('Kirim Kode OTP'));
      await tester.pumpAndSettle();

      // Incomplete OTP check
      await tester.enterText(find.byKey(const Key('otp-digit-0')), '1');
      await tester.tap(find.text('Verifikasi & Masuk'));
      await tester.pumpAndSettle();
      expect(
        find.text('Masukkan 6 digit kode OTP secara lengkap.'),
        findsOneWidget,
      );

      // Go back to login & open Register to check password mismatch
      await tester.pageBack();
      await tester.pumpAndSettle();
      final loginScroll = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Daftar akun baru'),
        150,
        scrollable: loginScroll,
      );
      await tester.tap(find.text('Daftar akun baru'));
      await tester.pumpAndSettle();

      final registerScroll = find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contoh: Maria Lende'),
        'Maria Lende',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '081234567890'),
        '081234567890',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'nama@email.com'),
        'maria@email.com',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Minimal 6 karakter'),
        150,
        scrollable: registerScroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Minimal 6 karakter'),
        'password123',
      );
      await tester.scrollUntilVisible(
        find.widgetWithText(TextFormField, 'Ulangi kata sandi'),
        150,
        scrollable: registerScroll,
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi kata sandi'),
        'berbeda123',
      );
      await tester.scrollUntilVisible(
        find.text('Daftar Sekarang'),
        150,
        scrollable: registerScroll,
      );
      await tester.tap(find.text('Daftar Sekarang'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi kata sandi tidak cocok'), findsOneWidget);
    },
  );
}
