import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';

import '../../../core/auth/auth_session.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/design_system.dart';
import '../../auth/data/patient_auth_service.dart';
import '../data/patient_home_repository.dart';
import '../data/patient_portal_repository.dart';
import '../domain/patient_models.dart';
import 'patient_home_screen.dart';

class _HomeData implements PatientHomeRepository {
  const _HomeData(this.data);
  final PatientHomeData data;
  @override
  Future<PatientHomeData> load() async => data;
}

class PatientPortal extends StatefulWidget {
  const PatientPortal({super.key, required this.session, required this.onSignOut});
  final UserSession session;
  final VoidCallback onSignOut;
  @override
  State<PatientPortal> createState() => _PatientPortalState();
}

class _PatientPortalState extends State<PatientPortal> {
  bool get demo => widget.session.uid.startsWith('demo-');
  late final PatientPortalRepository repository = PatientPortalRepository(widget.session.uid);
  final addresses = <PatientAddress>[];
  final orders = <DemoBooking>[];
  final notices = <String>[];
  final liveNotices = ValueNotifier<Map<String, String>>(<String, String>{});
  StreamSubscription<RemoteMessage>? foregroundMessages, openedMessages;
  StreamSubscription<String>? fcmTokenRefreshSub;
  final _authService = const PatientAuthService();
  int activeAddress = 0;
  late String name = widget.session.fullName;
  late String phone = widget.session.phoneNumber ?? '';
  late String rm = widget.session.noRmRs ?? '';
  String gender = '';
  DateTime? birth;
  final config = AppConfig.current;

  @override
  void initState() {
    super.initState();
    if (demo) {
      addresses.add(PatientAddress('Rumah (contoh)', 'Alamat sintetis untuk pengujian', config.hospitalLatitude + .01, config.hospitalLongitude));
    } else if (Firebase.apps.isNotEmpty) {
      _authService.syncFcmToken(widget.session.uid);
      fcmTokenRefreshSub = _authService.listenFcmTokenRefresh(widget.session.uid);
      foregroundMessages = FirebaseMessaging.onMessage.listen((message) => receiveMessage(message));
      openedMessages = FirebaseMessaging.onMessageOpenedApp.listen((message) => receiveMessage(message, navigate: true));
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final message = await FirebaseMessaging.instance.getInitialMessage();
          if (mounted && message != null) await receiveMessage(message, navigate: true);
        } catch (_) { /* Platform FCM setup not available. */ }
      });
    }
  }
  @override
  void dispose() {
    fcmTokenRefreshSub?.cancel();
    foregroundMessages?.cancel();
    openedMessages?.cancel();
    liveNotices.dispose();
    super.dispose();
  }
  Future<void> receiveMessage(RemoteMessage message, {bool navigate = false}) async {
    // Proposed FCM payload: patient_uid and booking_id. Verify ownership before use.
    final id = message.data['booking_id'];
    if (!mounted || demo || message.data['patient_uid'] != widget.session.uid || id is! String || id.isEmpty || id.contains('/')) return;
    try {
      final booking = await repository.booking(id).first;
      if (!mounted || booking == null) return;
      liveNotices.value = {...liveNotices.value, id: 'Pembaruan pesanan: ${bookingLabel('${booking['status']}')}'};
      if (navigate && mounted) await open(realOrder(id));
    } catch (_) { /* Reject inaccessible or foreign booking notifications. */ }
  }
  Widget realOrder(String id) => live('Detail Pesanan', repository.booking(id), (data) {
    if (data == null) return const Center(child: Text('Pesanan tidak tersedia'));
    final status = '${data['status'] ?? ''}';
    final pricing = data['pricing'] is Map ? data['pricing'] as Map : const <String, dynamic>{};
    final paymentSummary = data['payment_summary'] is Map ? data['payment_summary'] as Map : const <String, dynamic>{};
    final grandTotal = (pricing['grand_total'] as num?)?.toInt() ?? 0;
    final payStatus = '${paymentSummary['status'] ?? 'unpaid'}';
    final payMethod = '${paymentSummary['method'] ?? 'cod'}';
    return listBody([
      Text('${data['booking_number'] ?? id}', style: Theme.of(context).textTheme.labelLarge),
      Text('${data['package_name'] ?? ''}', style: Theme.of(context).textTheme.titleLarge),
      gap(),
      ...timeline(status),
      gap(),
      Text('Petugas: ${data['assigned_staff_name'] ?? 'Belum ditugaskan'}'),
      if (data['courier_name'] != null) Text('Kurir: ${data['courier_name']}'),
      Text('Total tagihan: ${rupiah(grandTotal)}'),
      Text('Metode pembayaran: ${payMethod.toUpperCase()} ($payStatus)'),
      if (status == 'waiting_payment' && payStatus == 'unpaid') ...[
        gap(),
        PrimaryButton(
          label: 'Bayar / Upload Bukti QRIS',
          onPressed: () => open(_LivePaymentPage(
            bookingId: id,
            total: grandTotal,
            repository: repository,
          )),
        ),
      ],
    ]);
  });
  double distance(PatientAddress a) => distanceKm(config.hospitalLatitude, config.hospitalLongitude, a.latitude, a.longitude);
  void message(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) setState(() {});
  }
  Future<void> logout() async {
    try {
      if (!demo && Firebase.apps.isNotEmpty) await FirebaseAuth.instance.signOut();
      if (mounted) widget.onSignOut();
    } catch (_) { if (mounted) message('Gagal keluar. Coba lagi.'); }
  }
  Widget page(String title, List<Widget> children) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: ListView(padding: AppSpacing.pagePadding, children: [if (demo) const Text('MODE DEMO • Bukan transaksi atau data medis nyata'), ...children])));
  Widget unavailable(String title, String reason) => page(title, [EmptyStateView(icon: Icons.info_outline, title: 'Belum terhubung', subtitle: reason)]);
  Widget live<T>(String title, Stream<T> stream, Widget Function(T) render) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: StreamBuilder<T>(stream: stream, builder: (context, snap) {
    if (snap.hasError) return const Center(child: Padding(padding: EdgeInsets.all(20), child: Text('Data tidak dapat dibuka. Periksa sesi, koneksi dan izin Firestore.')));
    if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
    return render(snap.data as T);
  })));
  Widget listBody(List<Widget> children) => ListView(padding: AppSpacing.pagePadding, children: children);
  Widget gap() => const SizedBox(height: 12);

  @override
  Widget build(BuildContext context) {
    final user = widget.session;
    final active = firstOrNull(orders.where((o) => !isFinished(o.status)));
    Widget home(PatientHomeRepository homeRepo) => PatientHomeScreen(session: UserSession(uid: user.uid, fullName: name, role: user.role, email: user.email, phoneNumber: phone, noRmRs: rm), onSignOut: logout, repository: homeRepo, isDemo: demo,
      onAddresses: () => open(addressPage()), onCatalog: (title) { final category = patientCategories.entries.firstWhere((e) => e.value == title).key; open(catalog(category)); },
      onOrders: () => open(orderPage()), onNotifications: () => open(notificationPage()), onProfile: () => open(profilePage()));
    if (demo) return home(_HomeData(PatientHomeData(addresses: addresses.isEmpty ? [] : [addresses[activeAddress].label], promo: 'Contoh promo 5% — bukan penawaran resmi', promoBadge: 'DEMO 5%', booking: active == null ? null : PatientBookingSummary(service: active.package.name, status: bookingLabel(active.status)))));
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _homeOrders,
      builder: (context, orderSnap) {
        if (orderSnap.hasError) return home(const UnavailablePatientHomeRepository());
        if (!orderSnap.hasData) return home(const _HomeData(PatientHomeData(loading: true)));
        final row = firstOrNull(orderSnap.data!.where((r) => !isFinished('${r['status']}')));
        return StreamBuilder<List<PatientAddress>>(
          stream: _homeAddresses,
          builder: (context, addrSnap) {
            final addressLabels = (addrSnap.data ?? const <PatientAddress>[]).map((a) => a.label).toList();
            return StreamBuilder<List<PatientPromo>>(
              stream: _homePromos,
              builder: (context, promoSnap) {
                final topPromo = firstOrNull(promoSnap.data ?? const <PatientPromo>[]);
                final badge = topPromo == null
                    ? null
                    : (topPromo.discountType == 'percentage'
                        ? '${topPromo.discountValue}%'
                        : 'PROMO');
                return home(_HomeData(PatientHomeData(
                  addresses: addressLabels,
                  addressesAvailable: !addrSnap.hasError,
                  promo: topPromo?.title,
                  promoBadge: badge,
                  promoAvailable: !promoSnap.hasError,
                  booking: row == null
                      ? null
                      : PatientBookingSummary(
                          service: '${row['package_name'] ?? 'Pesanan'}',
                          status: bookingLabel('${row['status']}'),
                        ),
                )));
              },
            );
          },
        );
      },
    );
  }
  late final _homeOrders = repository.patientDocuments('bookings');
  late final _homeAddresses = repository.watchAddresses();
  late final _homePromos = repository.watchActivePromos();

  Widget catalog(String category) {
    Widget content(List<PatientPackage> packages) => packages.isEmpty ? const Center(child: Text('Belum ada paket aktif')) : listBody([
      if (demo) const Text('Tarif dan aturan dokumen berikut hanya contoh pengujian.'),
      for (final p in packages) ...[
        ServicePackageCard(
          packageName: p.name,
          description: '${p.description}\n${p.needsDocument ? p.document : 'Tidak memerlukan dokumen (sesuai data paket)'}',
          priceLabel: rupiah(p.price),
          requiresPrescription: p.document == 'Resep dokter',
          onTap: () => open(
            demo
                ? bookingForm(p)
                : _LiveBookingForm(
                    package: p,
                    repository: repository,
                    onManageAddresses: () => open(addressPage()),
                  ),
          ),
        ),
        gap(),
      ],
    ]);
    if (demo) return Scaffold(appBar: AppBar(title: Text(patientCategories[category]!)), body: content(demoPackages.where((p) => p.category == category).toList()));
    return live(patientCategories[category]!, repository.packages(category), content);
  }
  Widget detail(PatientPackage p) => page('Detail Paket', [
    Text(p.name, style: Theme.of(context).textTheme.headlineSmall),
    gap(),
    Text(p.description),
    gap(),
    Text('Tarif dasar: ${rupiah(p.price)}'),
    Text('Dokumen: ${p.needsDocument ? p.document : 'Tidak diwajibkan menurut data paket'}'),
    if (p.isPharmacy) ...[
      gap(),
      Text('Daftar Obat & Alkes RS Karitas', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      for (final item in pharmacyItemsForPackage(p))
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${item.unit} • ${item.categoryNote}'),
            trailing: Text(
              rupiah(item.price),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
        ),
    ],
    gap(),
    PrimaryButton(
      label: 'Pesan Sekarang',
      onPressed: () => open(
        demo
            ? bookingForm(p)
            : _LiveBookingForm(
                package: p,
                repository: repository,
                onManageAddresses: () => open(addressPage()),
              ),
      ),
    ),
  ]);

  Widget addressPage() {
    if (!demo) {
      return live('Alamat Tersimpan', repository.watchAddresses(), (liveAddresses) => listBody([
        for (final addr in liveAddresses)
          Card(
            child: ListTile(
              leading: Icon(addr.isPrimary ? Icons.check_circle : Icons.location_on_outlined),
              title: Text(addr.label),
              subtitle: Text('${addr.fullAddress}\n${addr.distanceFromRsKm.toStringAsFixed(2)} km dari RS'),
              onTap: () async {
                try {
                  await repository.setPrimaryAddress(addr.id);
                } catch (e) {
                  if (mounted) message('Gagal memperbarui alamat utama.');
                }
              },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit),
                    onPressed: () async {
                      final result = await Navigator.of(context).push<PatientAddress>(
                        MaterialPageRoute(builder: (_) => _AddressEditor(initial: addr)),
                      );
                      if (result != null && mounted) {
                        await repository.saveAddress(
                          addressId: addr.id,
                          label: result.label,
                          fullAddress: result.fullAddress,
                          district: result.district,
                          latitude: result.latitude,
                          longitude: result.longitude,
                          isPrimary: addr.isPrimary,
                        );
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      await repository.deleteAddress(addr.id);
                    },
                  ),
                ],
              ),
            ),
          ),
        if (liveAddresses.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Belum ada alamat tersimpan. Tambahkan alamat kunjungan Anda.'),
          ),
        PrimaryButton(
          label: 'Tambah alamat',
          onPressed: () async {
            final result = await Navigator.of(context).push<PatientAddress>(
              MaterialPageRoute(builder: (_) => const _AddressEditor()),
            );
            if (result != null && mounted) {
              await repository.saveAddress(
                label: result.label,
                fullAddress: result.fullAddress,
                district: result.district,
                latitude: result.latitude,
                longitude: result.longitude,
                isPrimary: liveAddresses.isEmpty,
              );
            }
          },
        ),
      ]));
    }
    return StatefulBuilder(builder: (context, update) => page('Alamat tersimpan', [
      for (var i = 0; i < addresses.length; i++) Card(child: ListTile(leading: Icon(i == activeAddress ? Icons.check_circle : Icons.location_on_outlined), title: Text(addresses[i].label), subtitle: Text('${addresses[i].fullAddress}\n${distance(addresses[i]).toStringAsFixed(2)} km (garis lurus)'), onTap: () { activeAddress = i; update(() {}); }, trailing: IconButton(icon: const Icon(Icons.edit), onPressed: () async { final result = await Navigator.of(context).push<PatientAddress>(MaterialPageRoute(builder: (_) => _AddressEditor(initial: addresses[i]))); if (result != null && context.mounted) update(() => addresses[i] = result); }))),
      PrimaryButton(label: 'Tambah alamat', onPressed: () async { final result = await Navigator.of(context).push<PatientAddress>(MaterialPageRoute(builder: (_) => const _AddressEditor())); if (result != null && context.mounted) update(() { addresses.add(result); activeAddress = addresses.length - 1; }); }),
    ]));
  }

  Widget bookingForm(PatientPackage p) => _BookingForm(package: p, addresses: addresses, activeAddress: activeAddress, onAddresses: () => open(addressPage()), onCheckout: (address, scheduled, notes, document) => open(_CheckoutPage(package: p, address: address, scheduled: scheduled, notes: notes, documentName: document, onSubmit: (order) { orders.insert(0, order); notices.insert(0, '${order.package.name}: ${bookingLabel(order.status)}'); } )));

  Widget orderPage() {
    Widget tabs(List<Widget> active, List<Widget> finished) => DefaultTabController(length: 2, child: Column(children: [const TabBar(tabs: [Tab(text: 'Aktif'), Tab(text: 'Riwayat')]), Expanded(child: TabBarView(children: [listBody(active.isEmpty ? [const Text('Belum ada pesanan aktif')] : active), listBody(finished.isEmpty ? [const Text('Belum ada riwayat')] : finished)]))]));
    if (demo) {
      return StatefulBuilder(builder: (context, update) {
      Widget item(DemoBooking o) => Card(child: ListTile(title: Text(o.package.name), subtitle: Text(bookingLabel(o.status)), trailing: const Icon(Icons.chevron_right), onTap: () async { await open(demoOrder(o)); if (context.mounted) update(() {}); }));
      return Scaffold(appBar: AppBar(title: const Text('Pesanan Pasien')), body: tabs(orders.where((o) => !isFinished(o.status)).map(item).toList(), orders.where((o) => isFinished(o.status)).map(item).toList()));
      });
    }
    return live('Pesanan Pasien', repository.patientDocuments('bookings'), (rows) {
      Widget item(Map<String,dynamic> row) => Card(child: ListTile(title: Text('${row['package_name'] ?? 'Pesanan'}'), subtitle: Text(bookingLabel('${row['status']}')), onTap: () => open(realOrder('${row['_id']}'))));
      return tabs(rows.where((r) => !isFinished('${r['status']}')).map(item).toList(), rows.where((r) => isFinished('${r['status']}')).map(item).toList());
    });
  }
  List<Widget> timeline(String status) {
    final index = bookingStages.indexOf(status);
    return [Text('Status: ${bookingLabel(status)}'), for (var i=0;i<bookingStages.length;i++) ListTile(dense: true, leading: Icon(i < index ? Icons.check_circle : i == index ? Icons.radio_button_checked : Icons.radio_button_unchecked), title: Text(bookingLabel(bookingStages[i])))];
  }
  Widget demoOrder(DemoBooking o) => StatefulBuilder(builder: (context, update) => page('Detail Pesanan', [Text(o.id), Text(o.package.name), Text(o.address.fullAddress), if (!o.package.isPharmacy) Text('Jadwal: ${o.scheduled.toLocal()}'), if (o.notes.isNotEmpty) Text('Catatan demo: ${o.notes}'), if (o.documentName.isNotEmpty) Text('Lampiran lokal: ${o.documentName}'), Text('Total: ${rupiah(o.total)}'), Text('Metode: ${o.method}'), ...timeline(o.status), Text('Petugas: ${bookingStages.indexOf(o.status) >= 3 ? 'Petugas Demo (contoh)' : 'Belum ditugaskan'}'), if (bookingStages.indexOf(o.status) >= 3) Text('Peran: ${const {'keperawatan':'Perawat','fisioterapi':'Fisioterapis','farmasi':'Kurir RS','lab':'Analis Lab'}[o.package.category] ?? '-'}'),
    if (o.status == 'waiting_price') PrimaryButton(label: 'Simulasi tagihan farmasi', onPressed: () => update(() { o.servicePrice = 125000; o.status = 'waiting_payment'; notices.insert(0, 'Tagihan farmasi demo tersedia'); })),
    if (o.status == 'waiting_payment' && (o.method == 'Belum dipilih' || (o.method == 'QRIS' && o.proofName == null))) ...[PrimaryButton(label: 'Pilih pembayaran demo', onPressed: () async { final result = await Navigator.of(context).push<_PaymentResult>(MaterialPageRoute(builder: (_) => _PaymentPage(total: o.total!))); if (result != null && context.mounted) update(() { o.method = result.method; o.proofName = result.proofName; o.status = result.method == 'COD' ? 'searching_staff' : 'waiting_payment'; }); }), if (o.proofName != null) Text('Bukti lokal: ${o.proofName}')],
    if (o.proofName != null) Text('Bukti QRIS lokal: ${o.proofName}'),
    if (!isFinished(o.status) && o.status != 'waiting_price' && !(o.status == 'waiting_payment' && o.method == 'Belum dipilih')) TextButton(onPressed: () => update(() { final i = bookingStages.indexOf(o.status); if (i >= 0 && i < bookingStages.length-1) { o.status = o.status == 'pending_verification' && o.method == 'COD' ? 'searching_staff' : bookingStages[i+1]; notices.insert(0, '${o.package.name}: ${bookingLabel(o.status)} (simulasi)'); } }), child: const Text('Simulasi status petugas/admin (demo saja)')),
  ]));

  Widget records() {
    if (demo) return page('Rekam Medis & Hasil Lab', [const Text('Contoh rekam medis sintetis'), for (final o in orders.where((o) => o.status == 'completed' && !o.package.isPharmacy)) ListTile(title: Text('Catatan simulasi: ${o.package.name}'), subtitle: Text(o.id), onTap: () => open(page('Rekam Tindakan Demo', [Text(o.package.name), const Text('Kunjungan selesai dalam simulasi. Tidak ada hasil pemeriksaan klinis nyata.')] ))), const Divider(), ListTile(title: const Text('Catatan asuhan keperawatan (demo)'), onTap: () => open(page('Detail Catatan', [const Text('Tekanan darah: 120/80 mmHg\nNadi: 78 bpm\nSuhu: 36,5 °C\nPernapasan: 18/menit\nSpO2: 98%\nCatatan: contoh data, bukan hasil pemeriksaan.')]))) , ListTile(title: const Text('Evaluasi fisioterapi (demo)'), onTap: () => open(page('Detail Evaluasi', [const Text('Catatan evaluasi sintetis; tidak untuk keputusan klinis.')]))), ListTile(title: const Text('Hasil lab (demo)'), subtitle: const Text('Lampiran sintetis untuk uji viewer'), onTap: () => open(page('Hasil Lab Demo', [Image.asset('assets/images/patient_demo_lab.png'), TextButton.icon(onPressed: () async { try { final bytes = await rootBundle.load('assets/images/patient_demo_lab.png'); await FilePicker.saveFile(fileName: 'hasil_lab_DEMO.png', bytes: bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes)); } catch (_) { if (mounted) message('Fitur simpan tidak tersedia pada perangkat ini.'); } }, icon: const Icon(Icons.download), label: const Text('Unduh contoh gambar'))])))]);
    return live('Rekam Medis & Hasil Lab', repository.patientDocuments('medical_records'), (rows) => listBody(rows.isEmpty ? [const Text('Belum ada rekam medis')] : [for (final row in rows) ListTile(title: Text('${row['record_type'] ?? 'Catatan medis'}'), subtitle: Text('${row['staff_name'] ?? ''}'), onTap: () => open(page('Detail Rekam Medis', [Text('${row['clinical_notes'] ?? ''}'), if (row['vital_signs'] is Map) for (final entry in (row['vital_signs'] as Map).entries) Text('${entry.key}: ${entry.value ?? '-'}'), if (row['attachment_urls'] is List) for (final url in row['attachment_urls'] as List) TextButton(onPressed: () async { final uri = Uri.tryParse('$url'); if (uri == null || uri.scheme != 'https' || !['firebasestorage.googleapis.com','storage.googleapis.com'].contains(uri.host)) { if (mounted) message('URL lampiran tidak didukung.'); return; } try { if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) message('Lampiran gagal dibuka.'); } catch (_) { if (mounted) message('Lampiran gagal dibuka.'); } }, child: const Text('Buka / unduh lampiran melalui browser'))])))]));
  }
  Widget notificationPage() => demo ? page('Notifikasi', notices.isEmpty ? [const Text('Belum ada notifikasi demo')] : [for (final n in notices) ListTile(leading: const Icon(Icons.notifications_outlined), title: Text(n))]) : ValueListenableBuilder<Map<String,String>>(valueListenable: liveNotices, builder: (context, messages, _) => page('Notifikasi', [
    const Text('Riwayat lokal selama sesi. Registrasi token dan riwayat server menunggu backend.'),
    TextButton(onPressed: () async { try { final settings = await FirebaseMessaging.instance.requestPermission(); if (context.mounted) showMessage(context, 'Izin: ${settings.authorizationStatus.name}'); } catch (_) { if (context.mounted) showMessage(context, 'Izin FCM belum tersedia pada platform ini.'); } }, child: const Text('Aktifkan izin notifikasi')),
    if (messages.isEmpty) const Text('Belum ada notifikasi diterima dalam sesi ini'),
    for (final item in messages.entries) ListTile(title: Text(item.value), onTap: () => open(realOrder(item.key))),
  ]));
  Widget profilePage() {
    if (!demo) {
      return live('Profil Pasien', repository.profile(), (row) {
        final fullName = '${row?['full_name'] ?? name}';
        final phoneNumber = '${row?['phone_number'] ?? phone}';
        final noRm = '${row?['no_rm_rs'] ?? rm}';
        final rawGender = row?['gender'] as String?;
        final genderLabel = rawGender == 'L'
            ? 'Laki-laki'
            : rawGender == 'P'
                ? 'Perempuan'
                : 'Tidak diisi';
        final birthTs = row?['birth_date'];
        final birthDate = birthTs is Timestamp ? birthTs.toDate() : null;
        return listBody([
          Text(fullName, style: Theme.of(context).textTheme.titleLarge),
          Text(phoneNumber),
          Text('No. RM RS: ${noRm.isEmpty ? '-' : noRm}'),
          Text('Tanggal lahir: ${birthDate == null ? '-' : birthDate.toLocal().toString().split(' ').first}'),
          Text('Jenis kelamin: $genderLabel'),
          gap(),
          PrimaryButton(
            label: 'Edit Profil',
            onPressed: () async {
              final result = await Navigator.of(context).push<_ProfileValues>(
                MaterialPageRoute(
                  builder: (_) => _ProfileEditor(
                    initial: _ProfileValues(fullName, phoneNumber, noRm, genderLabel, birthDate),
                  ),
                ),
              );
              if (result != null && mounted) {
                final mappedGender = result.gender == 'Laki-laki'
                    ? 'L'
                    : result.gender == 'Perempuan'
                        ? 'P'
                        : null;
                await repository.updateProfile(
                  fullName: result.name,
                  phoneNumber: result.phone,
                  noRmRs: result.rm,
                  gender: mappedGender,
                  birthDate: result.birth,
                );
                if (mounted) message('Profil berhasil diperbarui.');
              }
            },
          ),
          const Divider(),
          ListTile(title: const Text('Alamat tersimpan'), onTap: () => open(addressPage())),
          ListTile(title: const Text('Rekam Medis & Hasil Lab'), onTap: () => open(records())),
          ListTile(title: const Text('Notifikasi'), onTap: () => open(notificationPage())),
        ]);
      });
    }
    return StatefulBuilder(builder: (context, update) => page('Profil Pasien', [Text(name), Text(phone.isEmpty ? 'Nomor HP belum diisi' : phone), Text('No. RM: $rm'), Text('Tanggal lahir: ${birth == null ? '-' : birth!.toLocal().toString().split(' ').first}'), Text('Jenis kelamin: $gender'), PrimaryButton(label: 'Edit profil demo', onPressed: () async { final result = await Navigator.of(context).push<_ProfileValues>(MaterialPageRoute(builder: (_) => _ProfileEditor(initial: _ProfileValues(name,phone,rm,gender,birth)))); if (result != null && context.mounted) update(() { name=result.name; phone=result.phone; rm=result.rm; gender=result.gender; birth=result.birth; }); }), ListTile(title: const Text('Kelola alamat'), onTap: () => open(addressPage())), ListTile(title: const Text('Rekam Medis & Hasil Lab'), onTap: () => open(records())), ListTile(title: const Text('Notifikasi'), onTap: () => open(notificationPage()))]));
  }
}

T? firstOrNull<T>(Iterable<T> values) => values.isEmpty ? null : values.first;
String? requiredText(String? value) => value == null || value.trim().isEmpty ? 'Wajib diisi' : null;
void showMessage(BuildContext context, String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class _AddressEditor extends StatefulWidget {
  const _AddressEditor({this.initial});
  final PatientAddress? initial;
  @override
  State<_AddressEditor> createState() => _AddressEditorState();
}
class _AddressEditorState extends State<_AddressEditor> {
  final key = GlobalKey<FormState>();
  late final label = TextEditingController(text: widget.initial?.label ?? '');
  late final address = TextEditingController(text: widget.initial?.fullAddress ?? '');
  late LatLng point = LatLng(widget.initial?.latitude ?? AppConfig.current.hospitalLatitude, widget.initial?.longitude ?? AppConfig.current.hospitalLongitude);
  final controller = MapController();
  bool mapReady = false, chosen = false, finding = false;
  @override
  void initState() { super.initState(); chosen = widget.initial != null; }
  @override
  void dispose() { label.dispose(); address.dispose(); controller.dispose(); super.dispose(); }
  void select(LatLng value) { setState(() { point=value; chosen=true; }); if (mapReady) controller.move(value, 15); }
  Future<void> gps() async {
    setState(() => finding=true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw StateError('Aktifkan layanan lokasi');
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw StateError('Izin lokasi tidak diberikan');
      final result = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 20));
      if (mounted) select(LatLng(result.latitude,result.longitude));
    } catch (_) { if (mounted) showMessage(context,'GPS tidak tersedia. Pilih pin secara manual.'); }
    finally { if (mounted) setState(() => finding=false); }
  }
  @override
  Widget build(BuildContext context) {
    final config = AppConfig.current;
    final distance = distanceKm(config.hospitalLatitude,config.hospitalLongitude,point.latitude,point.longitude);
    return Scaffold(appBar: AppBar(title: Text(widget.initial == null ? 'Tambah alamat' : 'Edit alamat')), body: SafeArea(child: Form(key:key, child: ListView(padding: AppSpacing.pagePadding, children: [
      const Text('Mode demo. Jangan masukkan alamat pasien asli. Peta menggunakan OpenStreetMap; jarak garis lurus, bukan jarak jalan.'),
      CustomTextField(controller: label,label:'Label alamat',validator:requiredText),
      const SizedBox(height:12), CustomTextField(controller: address,label:'Alamat lengkap',validator:requiredText,maxLines:3), const SizedBox(height:12),
      SizedBox(height:260, child: FlutterMap(mapController:controller, options: MapOptions(initialCenter:point,initialZoom:14,onMapReady: () => mapReady=true,onTap:(_, value) => select(value)), children: [
        TileLayer(urlTemplate:'https://tile.openstreetmap.org/{z}/{x}/{y}.png',userAgentPackageName:'com.karitascare.app'),
        MarkerLayer(markers:[Marker(point:point,width:44,height:44,child:const Icon(Icons.location_on,color:Colors.red,size:40))]),
        const Align(alignment: Alignment.bottomRight, child: ColoredBox(color: Colors.white, child: Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 10)))),
      ])),
      TextButton.icon(onPressed:finding ? null : gps,icon:const Icon(Icons.my_location),label:Text(finding?'Mencari lokasi...':'Gunakan GPS (opsional)')),
      Text('Koordinat: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}'),
      Text(chosen?'Jarak: ${distance.toStringAsFixed(2)} km / batas demo ${config.defaultMaxServiceRadiusKm} km':'Ketuk peta untuk menetapkan lokasi.'),
      if(chosen && distance > config.defaultMaxServiceRadiusKm) const Text('Di luar radius layanan demo. Alamat boleh disimpan, tetapi booking diblokir.',style:TextStyle(color:Colors.red)),
      const SizedBox(height:12), PrimaryButton(label:'Simpan alamat',onPressed:(){ if (!key.currentState!.validate()) return; if(!chosen){showMessage(context,'Pilih titik lokasi dahulu.');return;} Navigator.pop(context,PatientAddress(label.text.trim(),address.text.trim(),point.latitude,point.longitude)); }),
    ]))));
  }
}

class _AttachmentPicker extends StatefulWidget {
  const _AttachmentPicker({
    required this.title,
    required this.requiredDocument,
    this.onChanged,
    this.onFileChanged,
  });
  final String title;
  final bool requiredDocument;
  final ValueChanged<String?>? onChanged;
  final void Function(String? name, Uint8List? bytes)? onFileChanged;
  @override
  State<_AttachmentPicker> createState() => _AttachmentPickerState();
}
class _AttachmentPickerState extends State<_AttachmentPicker> {
  String? name;
  Uint8List? preview;
  void _notify(String? nextName, Uint8List? nextBytes) {
    widget.onChanged?.call(nextName);
    widget.onFileChanged?.call(nextName, nextBytes);
  }
  Future<void> photo(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(source:source,imageQuality:75,maxWidth:1600);
      if(image==null) return;
      if(await image.length()>10*1024*1024) throw StateError('File terlalu besar');
      final bytes=await image.readAsBytes();
      if(mounted) {
        setState((){name=image.name;preview=bytes;});
        _notify(name, bytes);
      }
    }catch(_){if(mounted) showMessage(context,'Foto tidak dapat dibuka. Gunakan file maksimal 10 MB.');}
  }
  Future<void> file() async {
    try {
      final selected=await FilePicker.pickFile(type:FileType.custom,allowedExtensions:['pdf','jpg','jpeg','png']);
      if(selected==null) return;
      final fileSize = await selected.length();
      if (fileSize == null || fileSize > 10 * 1024 * 1024) {
        throw StateError('Ukuran file tidak valid atau terlalu besar');
      }
      final bytes = await selected.readAsBytes();
      final isPdf = selected.extension?.toLowerCase() == 'pdf';
      if(mounted) {
        setState((){name=selected.name;preview=isPdf?null:bytes;});
        _notify(name, bytes);
      }
    }catch(_){if(mounted) showMessage(context,'File tidak dapat dibuka. Maksimal 10 MB.');}
  }
  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
    ImageUploadBox(title:widget.title,subtitle:'Format PDF/JPG/PNG, maksimal 10 MB.',isRequired:widget.requiredDocument,selectedFileName:name,onPickCamera:()=>photo(ImageSource.camera),onPickGallery:()=>photo(ImageSource.gallery),onRemove:(){setState((){name=null;preview=null;}); _notify(null, null);}),
    TextButton.icon(onPressed:file,icon:const Icon(Icons.attach_file),label:const Text('Pilih file PDF / gambar')),
    if(preview!=null) Image.memory(preview!,height:140,fit:BoxFit.contain,errorBuilder:(_,_,_)=>const Text('Pratinjau gambar gagal dibuka')),
  ]);
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({required this.package,required this.addresses,required this.activeAddress,required this.onAddresses,required this.onCheckout});
  final PatientPackage package;
  final List<PatientAddress> addresses;
  final int activeAddress;
  final Future<void> Function() onAddresses;
  final Future<void> Function(PatientAddress,DateTime,String,String) onCheckout;
  @override
  State<_BookingForm> createState()=>_BookingFormState();
}
class _BookingFormState extends State<_BookingForm> {
  final key=GlobalKey<FormState>();
  late int selected=widget.activeAddress;
  final notes=TextEditingController();
  final Map<String, int> _itemQty = {};
  DateTime? schedule;
  String? document;
  @override
  void dispose(){notes.dispose();super.dispose();}
  void _updateItemQty(HospitalPharmacyItem item, int delta) {
    setState(() {
      final next = (_itemQty[item.id] ?? 0) + delta;
      if (next <= 0) {
        _itemQty.remove(item.id);
      } else {
        _itemQty[item.id] = next;
      }
    });
  }
  String _buildBookingNotes(PatientPackage p) {
    final lines = <String>[];
    if (p.isPharmacy) {
      for (final item in pharmacyItemsForPackage(p)) {
        final qty = _itemQty[item.id] ?? 0;
        if (qty > 0) {
          lines.add('${item.name} × $qty (${rupiah(item.price * qty)})');
        }
      }
    }
    final manual = notes.text.trim();
    if (manual.isNotEmpty) lines.add(manual);
    return lines.join('\n');
  }
  @override
  Widget build(BuildContext context){
    final p=widget.package;
    final a=widget.addresses.isEmpty?null:widget.addresses[selected.clamp(0,widget.addresses.length-1).toInt()];
    final config=AppConfig.current;
    final distance=a==null?null:distanceKm(config.hospitalLatitude,config.hospitalLongitude,a.latitude,a.longitude);
    return Scaffold(appBar:AppBar(title:const Text('Form Booking')),body:SafeArea(child:Form(key:key,child:ListView(padding:AppSpacing.pagePadding,children:[
      const Text('SIMULASI • Jangan masukkan keluhan, resep, atau identitas pasien asli.'),Text(p.name,style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:12),
      if(widget.addresses.isNotEmpty) DropdownButtonFormField<int>(initialValue:selected.clamp(0,widget.addresses.length-1).toInt(),isExpanded:true,decoration:const InputDecoration(labelText:'Alamat kunjungan'),items:[for(var i=0;i<widget.addresses.length;i++)DropdownMenuItem(value:i,child:Text(widget.addresses[i].label,overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState(()=>selected=v!)),
      TextButton(onPressed:()async{await widget.onAddresses();if(mounted)setState((){});},child:const Text('Kelola alamat')),
      if(distance!=null) Text('Jarak garis lurus: ${distance.toStringAsFixed(2)} km'),
      if(distance!=null&&distance>config.defaultMaxServiceRadiusKm)const Text('Di luar radius layanan demo',style:TextStyle(color:Colors.red)),
      if(p.isPharmacy&&distance!=null)Text('Estimasi ongkir demo: ${rupiah(shippingCost(distance,config.defaultPharmacyRatePerKm))}'),
      if(!p.isPharmacy)DateTimePickerField(label:'Tanggal & jam kunjungan',value:schedule,pickTime:true,firstDate:DateTime(DateTime.now().year,DateTime.now().month,DateTime.now().day),onChanged:(v)=>setState(()=>schedule=v)),
      if(!(p.isPharmacy && resolvePharmacyPatientType(p.id)=='umum'))...[
        const SizedBox(height:12),
        CustomTextField(
          controller:notes,
          label:p.isOtc?'Daftar kebutuhan obat / alkes OTC':'Keluhan / catatan',
          maxLines:4,
          validator:(p.isOtc && _itemQty.isEmpty)?requiredText:null,
        ),
      ],
      if(p.isPharmacy)...[const SizedBox(height:12),_PharmacyQuickPicker(items:pharmacyItemsForPackage(p),quantities:_itemQty,onQtyChanged:_updateItemQty)],
      if(p.needsDocument)...[const SizedBox(height:12),_AttachmentPicker(title:p.document,requiredDocument:true,onChanged:(v)=>setState(()=>document=v))],
      const SizedBox(height:16),PrimaryButton(label:'Lanjut ke checkout',onPressed:()async{
        if(!key.currentState!.validate())return;
        if(a==null||distance==null){showMessage(context,'Pilih alamat dahulu.');return;}
        if(distance>config.defaultMaxServiceRadiusKm){showMessage(context,'Alamat di luar radius layanan.');return;}
        if(!p.isPharmacy&&(schedule==null||!schedule!.isAfter(DateTime.now()))){showMessage(context,'Pilih jadwal di masa mendatang.');return;}
        if(p.needsDocument&&document==null){showMessage(context,'Dokumen wajib dilampirkan.');return;}
        await widget.onCheckout(a,schedule??DateTime.now(),_buildBookingNotes(p),document??'');
      }),
    ]))));
  }
}

class _CheckoutPage extends StatefulWidget {
  const _CheckoutPage({required this.package,required this.address,required this.scheduled,required this.notes,required this.documentName,required this.onSubmit});
  final PatientPackage package;
  final PatientAddress address;
  final DateTime scheduled;
  final String notes,documentName;
  final ValueChanged<DemoBooking> onSubmit;
  @override
  State<_CheckoutPage> createState()=>_CheckoutPageState();
}
class _CheckoutPageState extends State<_CheckoutPage>{
  bool voucher=false,submitted=false;
  @override
  Widget build(BuildContext context){
    final p=widget.package,config=AppConfig.current;
    final distance=distanceKm(config.hospitalLatitude,config.hospitalLongitude,widget.address.latitude,widget.address.longitude);
    final shipping=p.isPharmacy?shippingCost(distance,config.defaultPharmacyRatePerKm):0;
    final eligible=!p.isPharmacy&&(p.price??0)>=100000;
    final discount=demoDiscount(p.price??0,voucher&&eligible);
    final total=p.price==null?null:p.price!+shipping-discount;
    return Scaffold(appBar:AppBar(title:const Text('Ringkasan Checkout')),body:SafeArea(child:ListView(padding:AppSpacing.pagePadding,children:[
      const Text('SIMULASI • Harga, voucher dan pembayaran bukan penawaran resmi RS.'),Text(p.name,style:Theme.of(context).textTheme.titleLarge),Text(widget.address.fullAddress),
      if(!p.isPharmacy)Text('Jadwal: ${widget.scheduled.toLocal()}'),if(widget.documentName.isNotEmpty)Text('Dokumen lokal: ${widget.documentName}'),
      if(!p.isPharmacy)Card(child:ListTile(title:const Text('Voucher DEMO5 • 5%'),subtitle:const Text('Minimal Rp 100.000; hanya layanan non-farmasi'),trailing:Checkbox(value:voucher,onChanged:eligible?(v)=>setState(()=>voucher=v??false):null),onTap:eligible?()=>setState(()=>voucher=!voucher):null)),
      Text('Harga layanan/obat: ${rupiah(p.price)}'),Text('Ongkir: ${rupiah(shipping)}'),Text('Potongan: ${rupiah(discount)}'),const Divider(),Text('Total: ${rupiah(total)}',style:Theme.of(context).textTheme.titleLarge),
      if(p.isPharmacy)const Text('Harga obat harus ditentukan farmasi terlebih dahulu.'),
      const SizedBox(height:16),PrimaryButton(label:p.isPharmacy?'Kirim permintaan demo':'Pilih metode pembayaran',onPressed:submitted?null:()async{
        _PaymentResult? payment;
        if(!p.isPharmacy){payment=await Navigator.of(context).push<_PaymentResult>(MaterialPageRoute(builder:(_)=>_PaymentPage(total:total!)));if(payment==null||!context.mounted)return;}
        if(!context.mounted)return;
        setState(()=>submitted=true);
        widget.onSubmit(DemoBooking(id:'DEMO-${DateTime.now().microsecondsSinceEpoch}',package:p,address:widget.address,scheduled:widget.scheduled,notes:widget.notes,documentName:widget.documentName,shipping:shipping,voucher:voucher,method:payment?.method??'Belum dipilih',proofName:payment?.proofName,status:p.isPharmacy?'waiting_price':'pending_verification',servicePrice:p.price));
        await showDialog<void>(context:context,builder:(ctx)=>AlertDialog(title:const Text('Pesanan demo dibuat'),content:const Text('Tidak ada transaksi dikirim ke RS. Lihat status melalui menu Pesanan.'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('OK'))]));
        if(context.mounted)Navigator.of(context).popUntil((route)=>route.isFirst);
      }),
    ])));
  }
}

class _PaymentResult{const _PaymentResult(this.method,this.proofName);final String method;final String? proofName;}
class _PaymentPage extends StatefulWidget{const _PaymentPage({required this.total});final int total;@override State<_PaymentPage> createState()=>_PaymentPageState();}
class _PaymentPageState extends State<_PaymentPage>{
  String method='COD';String? proof;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Metode Pembayaran')),body:SafeArea(child:ListView(padding:AppSpacing.pagePadding,children:[
    const Text('SIMULASI — tidak ada pembayaran nyata.'),Text('Nominal: ${rupiah(widget.total)}'),
    ListTile(title:const Text('Tunai di Tempat (COD)'),leading:Icon(method=='COD'?Icons.radio_button_checked:Icons.radio_button_unchecked),onTap:()=>setState(()=>method='COD')),
    ListTile(title:const Text('QRIS'),leading:Icon(method=='QRIS'?Icons.radio_button_checked:Icons.radio_button_unchecked),onTap:()=>setState(()=>method='QRIS')),
    if(method=='COD')const Text('Pada layanan nyata, bayar tunai kepada petugas/kurir saat tiba. Demo tidak menagih uang.')else ...[
      const Card(child:Padding(padding:EdgeInsets.all(20),child:Column(children:[Icon(Icons.qr_code_2,size:64),Text('PLACEHOLDER QRIS — TIDAK DAPAT DIPINDAI'),Text('Kode QRIS resmi belum terverifikasi. Jangan transfer uang.')]))),
      _AttachmentPicker(title:'Bukti pembayaran contoh',requiredDocument:true,onChanged:(v)=>setState(()=>proof=v)),
    ],
    const SizedBox(height:16),PrimaryButton(label:'Konfirmasi simulasi',onPressed:(){if(method=='QRIS'&&proof==null){showMessage(context,'Lampirkan bukti contoh.');return;}Navigator.pop(context,_PaymentResult(method,method=='QRIS'?proof:null));}),
  ])));
}

class _ProfileValues{const _ProfileValues(this.name,this.phone,this.rm,this.gender,this.birth);final String name,phone,rm,gender;final DateTime? birth;}
class _ProfileEditor extends StatefulWidget{const _ProfileEditor({required this.initial});final _ProfileValues initial;@override State<_ProfileEditor> createState()=>_ProfileEditorState();}
class _ProfileEditorState extends State<_ProfileEditor>{
  final key=GlobalKey<FormState>();late final name=TextEditingController(text:widget.initial.name),phone=TextEditingController(text:widget.initial.phone),rm=TextEditingController(text:widget.initial.rm);
  late String gender=widget.initial.gender;late DateTime? birth=widget.initial.birth;
  @override void dispose(){name.dispose();phone.dispose();rm.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Edit Profil Demo')),body:SafeArea(child:Form(key:key,child:ListView(padding:AppSpacing.pagePadding,children:[
    CustomTextField(label:'Nama lengkap',controller:name,validator:requiredText),const SizedBox(height:12),PhoneInputField(controller:phone,validator:(v)=>v==null||!RegExp(r'^(?:\+62|62|0)\d{8,13}$').hasMatch(v.trim())?'Nomor HP tidak valid':null),
    const SizedBox(height:12),CustomTextField(label:'No. RM RS (opsional)',controller:rm),const SizedBox(height:12),DateTimePickerField(label:'Tanggal lahir',value:birth,lastDate:DateTime.now(),onChanged:(v)=>setState(()=>birth=v)),const SizedBox(height:12),
    DropdownButtonFormField<String>(initialValue:gender.isEmpty?null:gender,decoration:const InputDecoration(labelText:'Jenis kelamin'),items:const [DropdownMenuItem(value:'Laki-laki',child:Text('Laki-laki')),DropdownMenuItem(value:'Perempuan',child:Text('Perempuan')),DropdownMenuItem(value:'Tidak diisi',child:Text('Tidak diisi'))],onChanged:(v)=>setState(()=>gender=v??'')),
    const SizedBox(height:16),PrimaryButton(label:'Simpan profil',onPressed:(){if(key.currentState!.validate())Navigator.pop(context,_ProfileValues(name.text.trim(),phone.text.trim(),rm.text.trim(),gender,birth));}),
  ]))));
}

class _LiveBookingForm extends StatefulWidget {
  const _LiveBookingForm({
    required this.package,
    required this.repository,
    required this.onManageAddresses,
  });

  final PatientPackage package;
  final PatientPortalRepository repository;
  final Future<void> Function() onManageAddresses;

  @override
  State<_LiveBookingForm> createState() => _LiveBookingFormState();
}

class _LiveBookingFormState extends State<_LiveBookingForm> {
  final _key = GlobalKey<FormState>();
  final _notes = TextEditingController();
  String? _selectedAddressId;
  DateTime? _schedule;
  String? _docName;
  Uint8List? _docBytes;
  final Map<String, int> _itemQty = {};

  void _updateItemQty(HospitalPharmacyItem item, int delta) {
    setState(() {
      final next = (_itemQty[item.id] ?? 0) + delta;
      if (next <= 0) {
        _itemQty.remove(item.id);
      } else {
        _itemQty[item.id] = next;
      }
    });
  }

  String _buildBookingNotes(PatientPackage p) {
    final lines = <String>[];
    if (p.isPharmacy) {
      for (final item in pharmacyItemsForPackage(p)) {
        final qty = _itemQty[item.id] ?? 0;
        if (qty > 0) {
          lines.add('${item.name} × $qty (${rupiah(item.price * qty)})');
        }
      }
    }
    final manual = _notes.text.trim();
    if (manual.isNotEmpty) lines.add(manual);
    return lines.join('\n');
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.package;
    return Scaffold(
      appBar: AppBar(title: const Text('Form Booking')),
      body: SafeArea(
        child: StreamBuilder<PatientGlobalConfig>(
          stream: widget.repository.watchGlobalConfig(),
          builder: (context, configSnap) {
            final config = configSnap.data;
            return StreamBuilder<List<PatientAddress>>(
              stream: widget.repository.watchAddresses(),
              builder: (context, addrSnap) {
                if (config == null || !addrSnap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final addresses = addrSnap.data!;
                PatientAddress? activeAddr;
                if (addresses.isNotEmpty) {
                  activeAddr = addresses.firstWhere(
                    (a) => a.id == _selectedAddressId,
                    orElse: () => addresses.first,
                  );
                }
                final distance = activeAddr == null
                    ? null
                    : distanceKm(
                        config.hospitalLatitude,
                        config.hospitalLongitude,
                        activeAddr.latitude,
                        activeAddr.longitude,
                      );
                final withinRadius =
                    distance != null &&
                    isWithinServiceRadius(distance, config.maxServiceRadiusKm);

                return Form(
                  key: _key,
                  child: ListView(
                    padding: AppSpacing.pagePadding,
                    children: [
                      Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 12),
                      if (addresses.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue: activeAddr!.id,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Alamat kunjungan'),
                          items: [
                            for (final a in addresses)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text(a.label, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => setState(() => _selectedAddressId = v),
                        ),
                      TextButton(
                        onPressed: widget.onManageAddresses,
                        child: const Text('Kelola alamat'),
                      ),
                      if (distance != null)
                        Text('Jarak dari RS: ${distance.toStringAsFixed(2)} km'),
                      if (distance != null && !withinRadius)
                        Text(
                          'Di luar radius layanan (${config.maxServiceRadiusKm} km)',
                          style: const TextStyle(color: Colors.red),
                        ),
                      if (p.isPharmacy && distance != null)
                        Text(
                          'Estimasi ongkir: ${rupiah(shippingCost(distance, config.pharmacyRatePerKm))}',
                        ),
                      if (!p.isPharmacy)
                        DateTimePickerField(
                          label: 'Tanggal & jam kunjungan',
                          value: _schedule,
                          pickTime: true,
                          firstDate: DateTime(
                            DateTime.now().year,
                            DateTime.now().month,
                            DateTime.now().day,
                          ),
                          onChanged: (v) => setState(() => _schedule = v),
                        ),
                      if (!(p.isPharmacy &&
                          resolvePharmacyPatientType(p.id) == 'umum')) ...[
                        const SizedBox(height: 12),
                        CustomTextField(
                          controller: _notes,
                          label: p.isOtc
                              ? 'Daftar kebutuhan obat / alkes OTC'
                              : 'Keluhan / catatan',
                          maxLines: 4,
                          validator:
                              (p.isOtc && _itemQty.isEmpty) ? requiredText : null,
                        ),
                      ],
                      if (p.isPharmacy) ...[
                        const SizedBox(height: 12),
                        _PharmacyQuickPicker(
                          items: pharmacyItemsForPackage(p),
                          quantities: _itemQty,
                          onQtyChanged: _updateItemQty,
                        ),
                      ],
                      if (p.needsDocument) ...[
                        const SizedBox(height: 12),
                        _AttachmentPicker(
                          title: p.document,
                          requiredDocument: true,
                          onFileChanged: (n, b) => setState(() {
                            _docName = n;
                            _docBytes = b;
                          }),
                        ),
                      ],
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'Lanjut ke checkout',
                        onPressed: () {
                          if (!_key.currentState!.validate()) return;
                          if (activeAddr == null || distance == null) {
                            showMessage(context, 'Pilih atau tambah alamat dahulu.');
                            return;
                          }
                          if (!withinRadius) {
                            showMessage(context, 'Alamat di luar radius layanan.');
                            return;
                          }
                          if (!p.isPharmacy &&
                              (_schedule == null || !_schedule!.isAfter(DateTime.now()))) {
                            showMessage(context, 'Pilih jadwal di masa mendatang.');
                            return;
                          }
                          if (p.needsDocument &&
                              (_docName == null || _docBytes == null)) {
                            showMessage(context, 'Dokumen wajib dilampirkan.');
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _LiveCheckoutPage(
                                package: p,
                                address: activeAddr!,
                                config: config,
                                distanceKmValue: distance,
                                scheduledAt: _schedule ?? DateTime.now(),
                                notes: _buildBookingNotes(p),
                                docName: _docName,
                                docBytes: _docBytes,
                                repository: widget.repository,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _LiveCheckoutPage extends StatefulWidget {
  const _LiveCheckoutPage({
    required this.package,
    required this.address,
    required this.config,
    required this.distanceKmValue,
    required this.scheduledAt,
    required this.notes,
    required this.docName,
    required this.docBytes,
    required this.repository,
  });

  final PatientPackage package;
  final PatientAddress address;
  final PatientGlobalConfig config;
  final double distanceKmValue;
  final DateTime scheduledAt;
  final String notes;
  final String? docName;
  final Uint8List? docBytes;
  final PatientPortalRepository repository;

  @override
  State<_LiveCheckoutPage> createState() => _LiveCheckoutPageState();
}

class _LiveCheckoutPageState extends State<_LiveCheckoutPage> {
  PatientPromo? _selectedPromo;
  String _method = 'cod';
  String? _proofName;
  Uint8List? _proofBytes;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.package;
    final shipping = p.isPharmacy
        ? shippingCost(widget.distanceKmValue, widget.config.pharmacyRatePerKm)
        : 0;
    final subtotal = p.price ?? 0;
    final discount = (!p.isPharmacy && _selectedPromo != null)
        ? _selectedPromo!.computeDiscount(subtotal, p.category)
        : 0;
    final total = p.isPharmacy ? null : (subtotal + shipping - discount);

    return Scaffold(
      appBar: AppBar(title: const Text('Ringkasan Checkout')),
      body: SafeArea(
        child: StreamBuilder<List<PatientPromo>>(
          stream: widget.repository.watchActivePromos(),
          builder: (context, promoSnap) {
            final promos = (promoSnap.data ?? const <PatientPromo>[])
                .where((pr) => pr.isEligibleFor(subtotal, p.category))
                .toList();

            return ListView(
              padding: AppSpacing.pagePadding,
              children: [
                Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                Text(widget.address.fullAddress),
                if (!p.isPharmacy)
                  Text('Jadwal: ${widget.scheduledAt.toLocal()}'),
                if (widget.docName != null)
                  Text('Dokumen: ${widget.docName}'),
                const SizedBox(height: 12),
                if (!p.isPharmacy && promos.isNotEmpty) ...[
                  const Text('Pilih Promo Tersedia', style: TextStyle(fontWeight: FontWeight.w600)),
                  for (final promo in promos)
                    Card(
                      child: ListTile(
                        leading: Icon(
                          _selectedPromo?.id == promo.id
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked,
                        ),
                        title: Text('${promo.code} • ${promo.title}'),
                        subtitle: Text(
                          'Potongan ${rupiah(promo.computeDiscount(subtotal, p.category))}',
                        ),
                        onTap: () => setState(() {
                          _selectedPromo =
                              _selectedPromo?.id == promo.id ? null : promo;
                        }),
                      ),
                    ),
                ],
                if (!p.isPharmacy) ...[
                  const SizedBox(height: 12),
                  const Text('Metode Pembayaran', style: TextStyle(fontWeight: FontWeight.w600)),
                  ListTile(
                    leading: Icon(
                      _method == 'cod'
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('Tunai di Tempat (COD)'),
                    onTap: () => setState(() => _method = 'cod'),
                  ),
                  ListTile(
                    leading: Icon(
                      _method == 'qris'
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    title: const Text('QRIS RS Karitas Weetabula'),
                    onTap: () => setState(() => _method = 'qris'),
                  ),
                  if (_method == 'qris') ...[
                    if (widget.config.hospitalQrisImageUrl.isNotEmpty)
                      Image.network(widget.config.hospitalQrisImageUrl, height: 180),
                    _AttachmentPicker(
                      title: 'Bukti Pembayaran QRIS',
                      requiredDocument: false,
                      onFileChanged: (n, b) => setState(() {
                        _proofName = n;
                        _proofBytes = b;
                      }),
                    ),
                  ],
                ],
                const Divider(),
                Text('Harga layanan/obat: ${rupiah(p.price)}'),
                Text('Ongkir: ${rupiah(shipping)}'),
                Text('Potongan promo: ${rupiah(discount)}'),
                const SizedBox(height: 4),
                Text(
                  'Total: ${rupiah(total)}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (p.isPharmacy)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Harga obat akan diinput oleh petugas farmasi setelah verifikasi.'),
                  ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: _submitting ? 'Memproses...' : 'Buat Pesanan',
                  onPressed: _submitting
                      ? null
                      : () async {
                          setState(() => _submitting = true);
                          try {
                            await widget.repository.createBooking(
                              package: p,
                              address: widget.address,
                              scheduledAt: widget.scheduledAt,
                              patientNotes: widget.notes,
                              prescriptionFileName: widget.docName,
                              prescriptionBytes: widget.docBytes,
                              promo: _selectedPromo,
                              paymentMethod: _method,
                              paymentProofFileName: _proofName,
                              paymentProofBytes: _proofBytes,
                            );
                            if (!context.mounted) return;
                            await showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Pesanan Berhasil Dibuat'),
                                content: const Text(
                                  'Pesanan Anda telah dikirim ke RS Karitas Weetabula. Pantau statusnya di menu Pesanan.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx),
                                    child: const Text('OK'),
                                  ),
                                ],
                              ),
                            );
                            if (context.mounted) {
                              Navigator.of(context).popUntil((route) => route.isFirst);
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showMessage(context, 'Gagal membuat pesanan: $e');
                            }
                          } finally {
                            if (mounted) setState(() => _submitting = false);
                          }
                        },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LivePaymentPage extends StatefulWidget {
  const _LivePaymentPage({
    required this.bookingId,
    required this.total,
    required this.repository,
  });

  final String bookingId;
  final int total;
  final PatientPortalRepository repository;

  @override
  State<_LivePaymentPage> createState() => _LivePaymentPageState();
}

class _LivePaymentPageState extends State<_LivePaymentPage> {
  String _method = 'qris';
  String? _proofName;
  Uint8List? _proofBytes;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pembayaran Tagihan')),
      body: SafeArea(
        child: ListView(
          padding: AppSpacing.pagePadding,
          children: [
            Text('Total Tagihan: ${rupiah(widget.total)}', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(
                _method == 'cod'
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: const Text('Tunai di Tempat (COD)'),
              onTap: () => setState(() => _method = 'cod'),
            ),
            ListTile(
              leading: Icon(
                _method == 'qris'
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
              ),
              title: const Text('QRIS'),
              onTap: () => setState(() => _method = 'qris'),
            ),
            if (_method == 'qris')
              _AttachmentPicker(
                title: 'Upload Bukti Pembayaran QRIS',
                requiredDocument: true,
                onFileChanged: (n, b) => setState(() {
                  _proofName = n;
                  _proofBytes = b;
                }),
              ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: _submitting ? 'Mengirim...' : 'Konfirmasi Pembayaran',
              onPressed: _submitting
                  ? null
                  : () async {
                      if (_method == 'qris' &&
                          (_proofName == null || _proofBytes == null)) {
                        showMessage(context, 'Lampirkan bukti pembayaran QRIS.');
                        return;
                      }
                      setState(() => _submitting = true);
                      try {
                        if (_method == 'qris') {
                          await widget.repository.submitQrisPaymentProof(
                            bookingId: widget.bookingId,
                            amount: widget.total,
                            fileName: _proofName!,
                            bytes: _proofBytes!,
                          );
                        } else {
                          await widget.repository.selectCodPaymentForBooking(
                            bookingId: widget.bookingId,
                            amount: widget.total,
                          );
                        }
                        if (context.mounted) {
                          showMessage(context, 'Informasi pembayaran diperbarui.');
                          Navigator.pop(context);
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showMessage(context, 'Gagal memperbarui pembayaran: $e');
                        }
                      } finally {
                        if (mounted) setState(() => _submitting = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _PharmacyQuickPicker extends StatefulWidget {
  const _PharmacyQuickPicker({
    required this.items,
    required this.quantities,
    required this.onQtyChanged,
  });

  final List<HospitalPharmacyItem> items;
  final Map<String, int> quantities;
  final void Function(HospitalPharmacyItem item, int delta) onQtyChanged;

  @override
  State<_PharmacyQuickPicker> createState() => _PharmacyQuickPickerState();
}

class _PharmacyQuickPickerState extends State<_PharmacyQuickPicker> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();

    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items
            .where(
              (i) =>
                  i.name.toLowerCase().contains(q) ||
                  i.categoryNote.toLowerCase().contains(q),
            )
            .toList();

    var estimatedTotal = 0;
    for (final item in widget.items) {
      estimatedTotal += (widget.quantities[item.id] ?? 0) * item.price;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Daftar Obat & Alkes RS Karitas',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Cari nama obat atau kegunaan...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _query = '');
                        },
                      )
                    : null,
                isDense: true,
                filled: true,
                fillColor: AppColors.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            if (filtered.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Obat tidak ditemukan.'),
              )
            else
              for (final item in filtered)
                _PharmacyStepperRow(
                  item: item,
                  qty: widget.quantities[item.id] ?? 0,
                  onIncrement: () => widget.onQtyChanged(item, 1),
                  onDecrement: () => widget.onQtyChanged(item, -1),
                ),
            if (estimatedTotal > 0) ...[
              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Estimasi Total Obat',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    rupiah(estimatedTotal),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PharmacyStepperRow extends StatelessWidget {
  const _PharmacyStepperRow({
    required this.item,
    required this.qty,
    required this.onIncrement,
    required this.onDecrement,
  });

  final HospitalPharmacyItem item;
  final int qty;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${item.unit} • ${rupiah(item.price)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (qty <= 0)
            IconButton(
              icon: const Icon(
                Icons.add_circle_outline,
                color: AppColors.primary,
              ),
              tooltip: 'Tambah ${item.name}',
              onPressed: onIncrement,
            )
          else
            Container(
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.remove,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    tooltip: 'Kurangi ${item.name}',
                    onPressed: onDecrement,
                  ),
                  Text(
                    '$qty',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.add,
                      size: 18,
                      color: AppColors.primary,
                    ),
                    tooltip: 'Tambah ${item.name}',
                    onPressed: onIncrement,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
