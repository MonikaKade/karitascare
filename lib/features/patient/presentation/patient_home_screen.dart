import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/design_system.dart';
import '../data/patient_home_repository.dart';
import 'patient_navigation.dart';

class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({super.key, required this.session,
    required this.onSignOut, required this.repository, this.isDemo = false,
    this.openUri, this.onAddresses, this.onCatalog, this.onOrders, this.onNotifications, this.onProfile, this.notificationNotices});

  final UserSession session;
  final VoidCallback onSignOut;
  final PatientHomeRepository repository;
  final bool isDemo;
  final Future<bool> Function(Uri)? openUri;
  final VoidCallback? onAddresses, onOrders, onNotifications, onProfile;
  final ValueChanged<String>? onCatalog;
  final ValueListenable<Map<String, String>>? notificationNotices;

  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  late Future<PatientHomeData> _data;
  String? _address;

  @override
  void initState() {
    super.initState();
    _data = widget.repository.load();
  }

  @override
  void didUpdateWidget(covariant PatientHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.repository != widget.repository) {
      _data = widget.repository.load();
      _address = null;
    }
  }

  void _retry() => setState(() { _data = widget.repository.load(); });

  void _notice(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _launch(Uri uri) async {
    try {
      final opened = await (widget.openUri?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
      if (!opened && mounted) {
        _notice('Tidak dapat membuka aplikasi. Gunakan nomor yang tertera.');
      }
    } catch (_) {
      if (mounted) _notice('Tidak dapat membuka aplikasi. Gunakan nomor yang tertera.');
    }
  }

  Future<void> _emergency() async {
    final config = AppConfig.current;
    final digits = config.emergencyPhone.replaceAll(RegExp(r'[^0-9]'), '');
    final whatsapp = digits.startsWith('0') ? '62${digits.substring(1)}' : digits;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: AppSpacing.pagePadding,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Emergency 24 Jam', style: AppTextStyles.h2),
              const SizedBox(height: AppSpacing.xs),
              Text(config.hospitalName),
              ListTile(leading: const Icon(Icons.call), title: const Text('Telepon Langsung'),
                subtitle: Text(config.emergencyPhone), onTap: () => Navigator.pop(context, 'call')),
              ListTile(leading: const Icon(Icons.chat), title: const Text('Chat WhatsApp Darurat'),
                subtitle: Text(config.emergencyPhone), onTap: () => Navigator.pop(context, 'chat')),
              ListTile(leading: const Icon(Icons.info_outline), title: const Text('Informasi RS'),
                subtitle: Text(config.infoPhone), onTap: () => Navigator.pop(context, 'info')),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'chat') {
      await _launch(Uri.https('wa.me', '/$whatsapp'));
    } else {
      final number = choice == 'info' ? config.infoPhone : config.emergencyPhone;
      await _launch(Uri(scheme: 'tel', path: number.replaceAll(RegExp(r'[^0-9+]'), '')));
    }
  }

  Future<void> _chooseAddress(List<String> addresses) async {
    if (addresses.isEmpty) {
      _notice('Daftar alamat belum tersedia. Pengelolaan alamat menyusul di Fase 3.');
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context, useSafeArea: true,
      builder: (context) => SafeArea(child: ListView(shrinkWrap: true, children: [
        const ListTile(title: Text('Pilih alamat aktif', style: AppTextStyles.titleMedium)),
        for (final address in addresses)
          ListTile(leading: const Icon(Icons.location_on_outlined), title: Text(address),
            trailing: address == (_address ?? addresses.first) ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, address)),
      ])),
    );
    if (mounted && selected != null) setState(() => _address = selected);
  }

  Widget _pillars() => LayoutBuilder(builder: (context, constraints) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final width = constraints.maxWidth / (scale < 1 ? 1 : scale);
    final columns = width >= 680 ? 4 : width >= 300 ? 2 : 1;
    final cardWidth = (constraints.maxWidth - (columns - 1) * AppSpacing.sm) / columns;
    Widget tile(String title, String asset) => SizedBox(width: cardWidth,
      child: ServiceCategoryCard(title: title, assetPath: asset,
        onTap: () { if (widget.onCatalog != null) { widget.onCatalog!(title); } else { _notice('Katalog belum tersedia.'); } }));
    return Wrap(spacing: AppSpacing.sm, runSpacing: AppSpacing.sm, children: [
      tile('Home Care Keperawatan', AppAssets.pillarKeperawatan),
      tile('Home Fisioterapi', AppAssets.pillarFisioterapi),
      tile('Home Farmasi', AppAssets.pillarFarmasi),
      tile('Home Lab', AppAssets.pillarLab),
    ]);
  });

  Widget _bookingCard(PatientBookingSummary booking) => Material(
    color: AppColors.white,
    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
    child: Padding(
      padding: AppSpacing.pagePadding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(booking.service, style: AppTextStyles.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Row(children: [
          const Icon(Icons.receipt_long_outlined, size: 20, color: AppColors.primary),
          const SizedBox(width: AppSpacing.xs),
          Expanded(child: Text(booking.status, style: AppTextStyles.bodyMedium)),
        ]),
        const Divider(height: AppSpacing.lg),
        Align(alignment: Alignment.centerRight, child: TextButton.icon(
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: widget.onOrders ?? () => _notice('Detail pesanan belum tersedia.'),
          icon: const Icon(Icons.arrow_forward_rounded, size: 20),
          iconAlignment: IconAlignment.end,
          label: const Text('Lihat status'),
        )),
      ]),
    ),
  );

  Widget _promo(String title, String badge) => Container(
    padding: AppSpacing.pagePadding,
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Icon(Icons.local_offer_outlined, size: 20, color: AppColors.primary),
        const SizedBox(width: AppSpacing.xs),
        Expanded(child: Text(badge, style: AppTextStyles.titleMedium.copyWith(color: AppColors.primary))),
      ]),
      const SizedBox(height: AppSpacing.xs),
      Text(title, style: AppTextStyles.bodyLarge),
    ]),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Beranda Pasien'), actions: [
      IconButton(
        tooltip: 'Notifikasi',
        icon: widget.notificationNotices == null
            ? const Icon(Icons.notifications_outlined)
            : ValueListenableBuilder<Map<String, String>>(
                valueListenable: widget.notificationNotices!,
                builder: (context, notices, _) => Badge.count(
                  count: notices.length,
                  isLabelVisible: notices.isNotEmpty,
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
        onPressed: widget.onNotifications ?? () => _notice('Pusat notifikasi belum tersedia.'),
      ),
      if (widget.onProfile != null) IconButton(tooltip: 'Profil', icon: const Icon(Icons.person_outline), onPressed: widget.onProfile),
      IconButton(tooltip: 'Keluar', icon: const Icon(Icons.logout), onPressed: widget.onSignOut),
    ]),
    bottomNavigationBar: widget.onOrders == null ? null : PatientNavigation(
      onOrders: widget.onOrders!,
      onProfile: widget.onProfile,
    ),
    body: SafeArea(child: FutureBuilder<PatientHomeData>(future: _data, builder: (context, snapshot) {
      final data = snapshot.data;
      final loading = snapshot.connectionState != ConnectionState.done || data?.loading == true;
      final addresses = data?.addresses ?? const <String>[];
      return ListView(padding: AppSpacing.pagePadding, children: [
        if (widget.isDemo) const Text('MODE DEMO • Data contoh', style: AppTextStyles.caption),
        Text('Halo, ${widget.session.fullName}', style: AppTextStyles.h1),
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.location_on_outlined),
          title: Text(data?.addressesAvailable == false ? 'Alamat belum terhubung' : (_address ?? (addresses.isEmpty ? 'Pilih alamat' : addresses.first))),
          subtitle: const Text('Alamat kunjungan'), trailing: const Icon(Icons.expand_more),
          onTap: widget.onAddresses ?? () => _chooseAddress(addresses)),
        const SizedBox(height: AppSpacing.sm),
        EmergencyButton(onTap: _emergency),
        const SizedBox(height: AppSpacing.xs),
        Text('Informasi RS: ${AppConfig.current.infoPhone}', style: AppTextStyles.caption),
        const SizedBox(height: AppSpacing.lg),
        const Text('4 Pilar Layanan Home Care', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        _pillars(),
        const SizedBox(height: AppSpacing.lg),
        const Text('Promo & Diskon Aktif', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        if (loading) const LoadingSkeleton(height: 88)
        else if (snapshot.hasError) const Text('Informasi promo belum tersedia.')
        else if (data?.promoAvailable == false) const Text('Data promo belum terverifikasi.')
        else if (data?.promo != null) _promo(data!.promo!, data.promoBadge ?? 'Promo')
        else const Text('Belum ada promo aktif.'),
        const SizedBox(height: AppSpacing.lg),
        const Text('Pesanan Berjalan', style: AppTextStyles.sectionTitle),
        const SizedBox(height: AppSpacing.sm),
        if (loading) const LoadingSkeleton(height: 100)
        else if (snapshot.hasError) EmptyStateView(icon: Icons.error_outline,
          title: 'Data pesanan belum tersedia', subtitle: 'Integrasi atau koneksi data belum tersedia.',
          actionLabel: 'Coba lagi', onAction: _retry)
        else if (data?.booking != null) _bookingCard(data!.booking!)
        else const EmptyStateView(icon: Icons.receipt_long_outlined, title: 'Belum ada pesanan berjalan'),
      ]);
    })),
  );
}
