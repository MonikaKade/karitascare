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
import '../../../core/storage/supabase_storage_service.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/design_system.dart';
import '../../auth/data/patient_auth_service.dart';
import '../data/patient_home_repository.dart';
import '../data/checkout_submission.dart';
import '../data/patient_portal_repository.dart';
import '../domain/patient_models.dart';
import '../../pharmacist/domain/pharmacy_models.dart';
import 'address_fields.dart';
import 'address_geocoding.dart';
import 'address_location.dart';
import 'saved_address_card.dart';
import 'address_save_button.dart';
import 'patient_home_screen.dart';
import 'patient_navigation.dart';
import 'pharmacy_summary.dart';
import 'service_checkout.dart';
import 'patient_notifications.dart';
import 'patient_profile_content.dart';

class _HomeData implements PatientHomeRepository {
  const _HomeData(this.data);
  final PatientHomeData data;
  @override
  Future<PatientHomeData> load() async => data;
}

class PatientPortal extends StatefulWidget {
  const PatientPortal({
    super.key,
    required this.session,
    required this.onSignOut,
  });
  final UserSession session;
  final VoidCallback onSignOut;
  @override
  State<PatientPortal> createState() => _PatientPortalState();
}

class _PatientPortalState extends State<PatientPortal> {
  // UI preference only. Pharmacy billing still starts after price verification.
  final _paymentPreferences = <String, String>{};

  bool get demo => widget.session.uid.startsWith('demo-');
  late final PatientPortalRepository repository = PatientPortalRepository(
    widget.session.uid,
  );
  final addresses = <PatientAddress>[];
  final orders = <DemoBooking>[];
  final notices = <String>[];
  late final PatientNotificationInbox notificationInbox =
      PatientNotificationInbox(widget.session.uid);
  StreamSubscription<RemoteMessage>? foregroundMessages, openedMessages;
  StreamSubscription<String>? fcmTokenRefreshSub;
  StreamSubscription<List<Map<String, dynamic>>>? _bookingNoticeSub;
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
      addresses.add(
        PatientAddress(
          'Rumah (contoh)',
          'Alamat sintetis untuk pengujian',
          config.hospitalLatitude + .01,
          config.hospitalLongitude,
        ),
      );
    } else if (Firebase.apps.isNotEmpty) {
      _authService.syncFcmToken(widget.session.uid);
      fcmTokenRefreshSub = _authService.listenFcmTokenRefresh(
        widget.session.uid,
      );
      foregroundMessages = FirebaseMessaging.onMessage.listen(
        (message) => receiveMessage(message),
      );
      openedMessages = FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => receiveMessage(message, navigate: true),
      );
      _bookingNoticeSub = repository.patientDocuments('bookings').listen((rows) {
        if (!mounted) return;
        final alerts = notificationInbox.syncFromBookings(
          rows,
          labelForStatus: bookingLabel,
          formatTotal: rupiah,
        );
        if (alerts.isNotEmpty) {
          showMessage(context, alerts.first);
        }
      }, onError: (_) {});
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          final message = await FirebaseMessaging.instance.getInitialMessage();
          if (mounted && message != null) {
            await receiveMessage(message, navigate: true);
          }
        } catch (_) {
          /* Platform FCM setup not available. */
        }
      });
    }
  }

  @override
  void dispose() {
    _bookingNoticeSub?.cancel();
    fcmTokenRefreshSub?.cancel();
    foregroundMessages?.cancel();
    openedMessages?.cancel();
    notificationInbox.dispose();
    super.dispose();
  }

  Future<void> receiveMessage(
    RemoteMessage message, {
    bool navigate = false,
  }) async {
    // Proposed FCM payload: patient_uid and booking_id. Verify ownership before use.
    final id = message.data['booking_id'];
    if (!mounted ||
        demo ||
        message.data['patient_uid'] != widget.session.uid ||
        id is! String ||
        id.isEmpty ||
        id.contains('/')) {
      return;
    }
    try {
      final booking = await repository.booking(id).first;
      if (!mounted || booking == null) return;
      notificationInbox.add(
        recipientUid: message.data['patient_uid'],
        bookingId: id,
        message: 'Pembaruan pesanan: ${bookingLabel('${booking['status']}')}',
      );
      if (navigate && mounted) await open(realOrder(id));
    } catch (_) {
      /* Reject inaccessible or foreign booking notifications. */
    }
  }

  Widget realOrder(
    String id,
  ) => live('Detail Pesanan', repository.booking(id), (data) {
    if (data == null) {
      return const Center(child: Text('Pesanan tidak tersedia'));
    }
    final status = '${data['status'] ?? ''}';
    final pricing = data['pricing'] is Map
        ? data['pricing'] as Map
        : const <String, dynamic>{};
    final paymentSummary = data['payment_summary'] is Map
        ? data['payment_summary'] as Map
        : const <String, dynamic>{};
    final pharmacy = data['category_id'] == 'farmasi';
    final estimateAvailable =
        pricing['estimated_total_available'] == true ||
        (pricing['estimated_total_available'] == null &&
            data['is_prescription_verified'] == true);
    final rawGrandTotal = pricing['grand_total'];
    final grandTotal = pharmacy && !estimateAvailable
        ? null
        : rawGrandTotal is num && rawGrandTotal.isFinite
        ? rawGrandTotal.toInt()
        : null;
    final pharmacyApproval = data['pharmacy_approval'] is Map
        ? data['pharmacy_approval'] as Map
        : const <String, dynamic>{};
    final proposal = PharmacyApprovalProposal.tryParse(pharmacyApproval);
    final awaitingPatientApproval =
        status == 'pending_patient_approval' &&
        pharmacyApproval['status'] == 'pending_patient_approval' &&
        proposal != null;
    final payStatus = '${paymentSummary['status'] ?? 'unpaid'}';
    final payMethod = '${paymentSummary['method'] ?? 'cod'}';
    return listBody([
      Text(
        '${data['booking_number'] ?? id}',
        style: Theme.of(context).textTheme.labelLarge,
      ),
      Text(
        '${data['package_name'] ?? ''}',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      gap(),
      ...timeline(
        status,
        isPharmacy: pharmacy,
        paymentMethod: payMethod,
        paymentStatus: payStatus,
      ),
      gap(),
      Text('Petugas: ${data['assigned_staff_name'] ?? 'Belum ditugaskan'}'),
      if (data['courier_name'] != null) Text('Kurir: ${data['courier_name']}'),
      if (data['prescription_url'] is String &&
          (data['prescription_url'] as String).trim().isNotEmpty) ...[
        gap(),
        _PrescriptionRecoveryCard(
          bookingId: id,
          path: data['prescription_url'] as String,
          repository: repository,
        ),
      ],
      if (pharmacy && awaitingPatientApproval) ...[
        const Text('Rincian pesanan sebelumnya'),
        Text('Total sebelumnya: ${rupiah(proposal.previousTotal)}'),
        for (final row
            in (pharmacyApproval['previous_items'] as List? ?? const []))
          Text(
            '${row['item_name']} • ${row['quantity']} × ${rupiah((row['unit_price'] as num?)?.toInt())}',
          ),
        const Text('Usulan Farmasi'),
        Text(
          'Total baru: ${rupiah(proposal.proposedTotal)}',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        for (final row
            in (pharmacyApproval['proposed_items'] as List? ?? const []))
          Text(
            '${row['item_name']} • ${row['quantity']} × ${rupiah((row['unit_price'] as num?)?.toInt())}',
          ),
        PrimaryButton(
          label: 'Setujui perubahan dengan ${payMethod.toUpperCase()}',
          onPressed: () async {
            try {
              await repository.approvePharmacyChange(
                id,
                proposalId: proposal.id,
                proposalVersion: proposal.version,
              );
            } catch (e) {
              if (mounted) message('Persetujuan gagal: $e');
            }
          },
        ),
        if (payMethod != 'cod')
          OutlinedButton(
            onPressed: () async {
              try {
                await repository.approvePharmacyChange(
                  id,
                  proposalId: proposal.id,
                  proposalVersion: proposal.version,
                  paymentMethod: 'cod',
                );
              } catch (e) {
                if (mounted) message('Persetujuan COD gagal: $e');
              }
            },
            child: const Text('Setujui perubahan dengan COD'),
          ),
        OutlinedButton(
          onPressed: () async {
            try {
              await repository.rejectPharmacyChange(
                id,
                proposalId: proposal.id,
                proposalVersion: proposal.version,
              );
            } catch (e) {
              if (mounted) message('Penolakan gagal: $e');
            }
          },
          child: const Text('Tolak perubahan'),
        ),
      ] else if (pharmacy && grandTotal == null) ...[
        const Text(pendingPharmacyPrice),
        Text(
          'Estimasi ongkir: ${rupiah((pricing['delivery_fee'] as num?)?.toInt())}',
        ),
      ] else if (pharmacy)
        VerifiedPharmacyBill(
          pricing: pricing,
          items: repository.pharmacyItems(id),
        )
      else
        Text('Total tagihan: ${rupiah(grandTotal)}'),
      Text('Metode pembayaran: ${payMethod.toUpperCase()} ($payStatus)'),
      if (payMethod == 'cod') ...[
        const SizedBox(height: 6),
        const Text(
          'Pembayaran Tunai (COD) dibayarkan langsung ke petugas/kurir saat tiba. Tidak perlu unggah bukti bayar.',
          style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
        ),
        if (grandTotal != null &&
            payStatus == 'unpaid' &&
            status == 'waiting_payment') ...[
          gap(),
          PrimaryButton(
            label: 'Konfirmasi Pesanan (COD)',
            onPressed: () async {
              try {
                await repository.selectCodPaymentForBooking(
                  bookingId: id,
                  amount: grandTotal,
                );
                if (mounted) {
                  message('Pesanan COD dikonfirmasi. Menunggu petugas/kurir.');
                }
              } catch (e) {
                if (mounted) {
                  message('Gagal mengonfirmasi COD: $e');
                }
              }
            },
          ),
        ],
      ] else if (grandTotal != null &&
          payStatus == 'unpaid' &&
          PatientPortalRepository.canPayBooking(
            status: status,
            approvalStatus: pharmacyApproval['status'] as String?,
          )) ...[
        gap(),
        PrimaryButton(
          label: 'Bayar / Upload Bukti QRIS',
          onPressed: () => open(
            _LivePaymentPage(
              initialMethod: _paymentPreferences[id] ?? payMethod,
              bookingId: id,
              total: grandTotal,
              pharmacyPricing: pharmacy ? pricing : null,
              repository: repository,
            ),
          ),
        ),
      ],
    ]);
  });
  double distance(PatientAddress a) => distanceKm(
    config.hospitalLatitude,
    config.hospitalLongitude,
    a.latitude,
    a.longitude,
  );
  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> open(Widget page) async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) setState(() {});
  }

  Future<void> logout() async {
    try {
      if (!demo && Firebase.apps.isNotEmpty) {
        await FirebaseAuth.instance.signOut();
      }
      if (mounted) widget.onSignOut();
    } catch (_) {
      if (mounted) message('Gagal keluar. Coba lagi.');
    }
  }

  Widget page(String title, List<Widget> children) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          if (demo)
            const Text('MODE DEMO • Bukan transaksi atau data medis nyata'),
          ...children,
        ],
      ),
    ),
  );
  Widget unavailable(String title, String reason) => page(title, [
    EmptyStateView(
      icon: Icons.info_outline,
      title: 'Belum terhubung',
      subtitle: reason,
    ),
  ]);
  Widget live<T>(
    String title,
    Stream<T> stream,
    Widget Function(T) render,
  ) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: StreamBuilder<T>(
        stream: stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Data tidak dapat dibuka. Periksa sesi, koneksi dan izin Firestore.',
                ),
              ),
            );
          }
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          return render(snap.data as T);
        },
      ),
    ),
  );
  Widget listBody(List<Widget> children) =>
      ListView(padding: AppSpacing.pagePadding, children: children);
  Widget gap() => const SizedBox(height: 12);

  @override
  Widget build(BuildContext context) {
    final user = widget.session;
    final active = firstOrNull(orders.where((o) => !isFinished(o.status)));
    Widget home(PatientHomeRepository homeRepo) => PatientHomeScreen(
      session: UserSession(
        uid: user.uid,
        fullName: name,
        role: user.role,
        email: user.email,
        phoneNumber: phone,
        noRmRs: rm,
      ),
      onSignOut: logout,
      repository: homeRepo,
      isDemo: demo,
      onAddresses: () => open(addressPage()),
      onCatalog: (title) {
        final category = patientCategories.entries
            .firstWhere((e) => e.value == title)
            .key;
        open(catalog(category));
      },
      onOrders: () => open(orderPage()),
      onNotifications: () => open(notificationPage()),
      onProfile: () => open(profilePage()),
      notificationNotices: notificationInbox.notices,
    );
    if (demo) {
      return home(
        _HomeData(
          PatientHomeData(
            addresses: addresses.isEmpty
                ? []
                : [addresses[activeAddress].label],
            promo: 'Contoh promo 5% — bukan penawaran resmi',
            promoBadge: 'DEMO 5%',
            booking: active == null
                ? null
                : PatientBookingSummary(
                    service: active.package.name,
                    status: bookingLabel(active.status),
                  ),
          ),
        ),
      );
    }
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _homeOrders,
      builder: (context, orderSnap) {
        if (orderSnap.hasError) {
          return home(const UnavailablePatientHomeRepository());
        }
        if (!orderSnap.hasData) {
          return home(const _HomeData(PatientHomeData(loading: true)));
        }
        final row = firstOrNull(
          orderSnap.data!.where((r) => !isFinished('${r['status']}')),
        );
        return StreamBuilder<List<PatientAddress>>(
          stream: _homeAddresses,
          builder: (context, addrSnap) {
            final addressLabels = (addrSnap.data ?? const <PatientAddress>[])
                .map((a) => a.label)
                .toList();
            return StreamBuilder<List<PatientPromo>>(
              stream: _homePromos,
              builder: (context, promoSnap) {
                final topPromo = firstOrNull(
                  promoSnap.data ?? const <PatientPromo>[],
                );
                final badge = topPromo == null
                    ? null
                    : (topPromo.discountType == 'percentage'
                          ? '${topPromo.discountValue}%'
                          : 'PROMO');
                return home(
                  _HomeData(
                    PatientHomeData(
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
                    ),
                  ),
                );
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
    Widget content(List<PatientPackage> packages) => packages.isEmpty
        ? const Center(child: Text('Belum ada paket aktif'))
        : listBody([
            if (demo)
              const Text(
                'Tarif dan aturan dokumen berikut hanya contoh pengujian.',
              ),
            for (final p in packages) ...[
              ServicePackageCard(
                packageName: p.name,
                description:
                    '${p.description}\n${p.needsDocument ? p.document : 'Tidak memerlukan dokumen (sesuai data paket)'}',
                priceLabel: rupiah(p.price),
                requiresPrescription: p.document == 'Resep dokter',
                onTap: () => open(
                  demo
                      ? bookingForm(p)
                      : _LiveBookingForm(
                          preferences: _paymentPreferences,
                          package: p,
                          repository: repository,
                          onManageAddresses: () => open(addressPage()),
                        ),
                ),
              ),
              gap(),
            ],
          ]);
    if (demo) {
      return Scaffold(
        appBar: AppBar(title: Text(patientCategories[category]!)),
        body: content(
          demoPackages.where((p) => p.category == category).toList(),
        ),
      );
    }
    return live(
      patientCategories[category]!,
      repository.packages(category),
      content,
    );
  }

  Widget detail(PatientPackage p) => page('Detail Paket', [
    Text(p.name, style: Theme.of(context).textTheme.headlineSmall),
    gap(),
    Text(p.description),
    gap(),
    Text('Tarif dasar: ${rupiah(p.price)}'),
    Text(
      'Dokumen: ${p.needsDocument ? p.document : 'Tidak diwajibkan menurut data paket'}',
    ),
    if (p.isPharmacy) ...[
      gap(),
      Text(
        'Daftar Obat & Alkes RS Karitas',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      for (final item in pharmacyItemsForPackage(p))
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(
              item.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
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
                preferences: _paymentPreferences,
                package: p,
                repository: repository,
                onManageAddresses: () => open(addressPage()),
              ),
      ),
    ),
  ]);

  void editSavedAddress(bool first, [PatientAddress? initial]) {
    open(
      _AddressEditor(
        initial: initial,
        onSave: (result) async {
          await repository.saveAddress(
            addressId: initial?.id,
            label: result.label,
            fullAddress: result.fullAddress,
            district: result.district,
            latitude: result.latitude,
            longitude: result.longitude,
            isPrimary: initial?.isPrimary ?? first,
          );
        },
      ),
    );
  }

  Widget addressPage() {
    if (!demo) {
      return live(
        'Alamat Tersimpan',
        repository.watchAddresses(),
        (liveAddresses) => listBody([
          for (final addr in liveAddresses)
            SavedAddressCard(
              address: addr,
              active: addr.isPrimary,
              distanceText:
                  '${addr.distanceFromRsKm.toStringAsFixed(2)} km dari RS',
              onSelect: () async {
                try {
                  await repository.setPrimaryAddress(addr.id);
                } catch (e) {
                  if (mounted) message('Gagal memperbarui alamat utama.');
                }
              },
              onEdit: () => editSavedAddress(false, addr),
              onDelete: () async {
                await repository.deleteAddress(addr.id);
              },
            ),
          if (liveAddresses.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Belum ada alamat tersimpan. Tambahkan alamat kunjungan Anda.',
              ),
            ),
          PrimaryButton(
            label: 'Tambah alamat',
            onPressed: () => editSavedAddress(liveAddresses.isEmpty),
          ),
        ]),
      );
    }
    return StatefulBuilder(
      builder: (context, update) {
        void editDemo([int? index]) {
          open(
            _AddressEditor(
              initial: index == null ? null : addresses[index],
              onSave: (result) async {
                update(() {
                  if (index == null) {
                    addresses.add(result);
                    activeAddress = addresses.length - 1;
                  } else {
                    addresses[index] = result;
                  }
                });
              },
            ),
          );
        }

        return page('Alamat tersimpan', [
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < addresses.length; i++)
            SavedAddressCard(
              address: addresses[i],
              active: i == activeAddress,
              distanceText:
                  '${distance(addresses[i]).toStringAsFixed(2)} km (garis lurus)',
              onSelect: () => update(() => activeAddress = i),
              onEdit: () => editDemo(i),
            ),
          PrimaryButton(label: 'Tambah alamat', onPressed: editDemo),
        ]);
      },
    );
  }

  Widget bookingForm(PatientPackage p) => _BookingForm(
    package: p,
    addresses: addresses,
    activeAddress: activeAddress,
    onAddresses: () => open(addressPage()),
    onCheckout: (address, scheduled, notes, document, selection) => open(
      _CheckoutPage(
        preferences: _paymentPreferences,
        selection: selection,
        package: p,
        address: address,
        scheduled: scheduled,
        notes: notes,
        documentName: document,
        onSubmit: (order) {
          orders.insert(0, order);
          notices.insert(
            0,
            '${order.package.name}: ${bookingLabel(order.status)}',
          );
        },
      ),
    ),
  );

  Widget orderPage() {
    Widget tabs(List<Widget> active, List<Widget> finished) =>
        DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const PatientOrderTabs(),
              Expanded(
                child: TabBarView(
                  children: [
                    listBody(
                      active.isEmpty
                          ? [const Text('Belum ada pesanan aktif')]
                          : active,
                    ),
                    listBody(
                      finished.isEmpty
                          ? [const Text('Belum ada riwayat')]
                          : finished,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
    if (demo) {
      return StatefulBuilder(
        builder: (context, update) {
          Widget item(DemoBooking o) => Card(
            child: ListTile(
              title: Text(o.package.name),
              subtitle: Text(bookingLabel(o.status)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await open(demoOrder(o));
                if (context.mounted) update(() {});
              },
            ),
          );
          return Scaffold(
            appBar: AppBar(title: const Text('Pesanan Pasien')),
            body: tabs(
              orders.where((o) => !isFinished(o.status)).map(item).toList(),
              orders.where((o) => isFinished(o.status)).map(item).toList(),
            ),
          );
        },
      );
    }
    return live('Pesanan Pasien', repository.patientDocuments('bookings'), (
      rows,
    ) {
      Widget item(Map<String, dynamic> row) => Card(
        child: ListTile(
          title: Text('${row['package_name'] ?? 'Pesanan'}'),
          subtitle: Text(bookingLabel('${row['status']}')),
          onTap: () => open(realOrder('${row['_id']}')),
        ),
      );
      return tabs(
        rows.where((r) => !isFinished('${r['status']}')).map(item).toList(),
        rows.where((r) => isFinished('${r['status']}')).map(item).toList(),
      );
    });
  }

  List<Widget> timeline(
    String status, {
    bool isPharmacy = false,
    String paymentMethod = 'cod',
    String paymentStatus = 'unpaid',
  }) {
    if (status == 'patient_rejected_change') {
      return [
        const ListTile(
          dense: true,
          leading: Icon(Icons.cancel_outlined, color: Colors.red),
          title: Text('Perubahan pesanan ditolak pasien'),
        ),
      ];
    }

    if (isPharmacy) {
      final isCod = paymentMethod.toLowerCase() == 'cod';
      final steps = isCod
          ? const <(String, String)>[
              ('received', 'Pesanan diterima'),
              ('packing', 'Paket dikemas'),
              ('assigned', 'Kurir ditugaskan'),
              ('on_the_way', 'Diantar kurir'),
              ('cod_paid', 'Diterima & konfirmasi COD'),
              ('completed', 'Pesanan selesai'),
            ]
          : const <(String, String)>[
              ('waiting_payment', 'Konfirmasi pembayaran QRIS'),
              ('received', 'Pesanan diterima'),
              ('packing', 'Paket dikemas'),
              ('assigned', 'Kurir ditugaskan'),
              ('on_the_way', 'Diantar kurir'),
              ('completed', 'Pesanan selesai'),
            ];

      final activeKey = switch (status) {
        'waiting_payment' || 'pending_verification' || 'pending_patient_approval' =>
          isCod ? 'received' : 'waiting_payment',
        'ready_to_pack' => 'received',
        'searching_staff' => 'packing',
        'assigned' => 'assigned',
        'on_the_way' => (isCod && paymentStatus == 'paid') ? 'cod_paid' : 'on_the_way',
        'in_progress' => isCod ? 'cod_paid' : 'on_the_way',
        'completed' => 'completed',
        _ => steps.first.$1,
      };
      final index = steps.indexWhere((s) => s.$1 == activeKey);
      final currentLabel = index >= 0 ? steps[index].$2 : bookingLabel(status);

      return [
        Text('Status: $currentLabel'),
        for (var i = 0; i < steps.length; i++)
          ListTile(
            dense: true,
            leading: Icon(
              i < index
                  ? Icons.check_circle
                  : i == index
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
            title: Text(steps[i].$2),
          ),
      ];
    }

    final effectiveStatus = switch (status) {
      'ready_to_pack' => 'searching_staff',
      'pending_verification' || 'pending_patient_approval' =>
        paymentMethod.toLowerCase() == 'cod'
            ? 'searching_staff'
            : 'waiting_payment',
      _ => status,
    };
    final index = bookingStages.indexOf(effectiveStatus);
    final headerLabel =
        index >= 0 ? bookingLabel(bookingStages[index]) : bookingLabel(status);
    return [
      Text('Status: $headerLabel'),
      for (var i = 0; i < bookingStages.length; i++)
        ListTile(
          dense: true,
          leading: Icon(
            i < index
                ? Icons.check_circle
                : i == index
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          title: Text(bookingLabel(bookingStages[i])),
        ),
    ];
  }

  Widget demoOrder(DemoBooking o) => StatefulBuilder(
    builder: (context, update) => page('Detail Pesanan', [
      Text(o.id),
      Text(o.package.name),
      Text(o.address.fullAddress),
      if (!o.package.isPharmacy) Text('Jadwal: ${o.scheduled.toLocal()}'),
      if (o.notes.isNotEmpty) Text('Catatan demo: ${o.notes}'),
      if (o.documentName.isNotEmpty) Text('Lampiran lokal: ${o.documentName}'),
      if (o.package.isPharmacy && o.total == null)
        const Text(pendingPharmacyPrice)
      else
        Text('Total: ${rupiah(o.total)}'),
      Text('Metode: ${o.method}'),
      ...timeline(o.status),
      Text(
        'Petugas: ${bookingStages.indexOf(o.status) >= bookingStages.indexOf('assigned') ? 'Petugas Demo (contoh)' : 'Belum ditugaskan'}',
      ),
      if (bookingStages.indexOf(o.status) >= bookingStages.indexOf('assigned'))
        Text(
          'Peran: ${const {'keperawatan': 'Perawat', 'fisioterapi': 'Fisioterapis', 'farmasi': 'Kurir RS', 'lab': 'Analis Lab'}[o.package.category] ?? '-'}',
        ),
      if (o.status == 'waiting_price')
        PrimaryButton(
          label: 'Simulasi tagihan farmasi',
          onPressed: () async {
            final amount = o.servicePrice ?? await requestDemoSubtotal(context);
            if (amount == null || !context.mounted) return;
            update(() {
              o.servicePrice = amount;
              o.status = 'waiting_payment';
              notices.insert(0, 'Tagihan farmasi demo tersedia');
            });
          },
        ),
      if (o.status == 'waiting_payment' &&
          (o.method == 'Belum dipilih' ||
              (o.method == 'QRIS' && o.proofName == null))) ...[
        PrimaryButton(
          label: 'Pilih pembayaran demo',
          onPressed: () async {
            final result = await Navigator.of(context).push<_PaymentResult>(
              MaterialPageRoute(
                builder: (_) => _PaymentPage(
                  total: o.total!,
                  initialMethod: _paymentPreferences[o.id] ?? "cod",
                ),
              ),
            );
            if (result != null && context.mounted) {
              update(() {
                o.method = result.method;
                o.proofName = result.proofName;
                o.status = result.method == 'COD'
                    ? 'searching_staff'
                    : 'waiting_payment';
              });
            }
          },
        ),
        if (o.proofName != null) Text('Bukti lokal: ${o.proofName}'),
      ],
      if (o.proofName != null) Text('Bukti QRIS lokal: ${o.proofName}'),
      if (!isFinished(o.status) &&
          o.status != 'waiting_price' &&
          !(o.status == 'waiting_payment' && o.method == 'Belum dipilih'))
        TextButton(
          onPressed: () => update(() {
            final i = bookingStages.indexOf(o.status);
            if (i >= 0 && i < bookingStages.length - 1) {
              o.status = o.status == 'pending_verification' && o.method == 'COD'
                  ? 'searching_staff'
                  : bookingStages[i + 1];
              notices.insert(
                0,
                '${o.package.name}: ${bookingLabel(o.status)} (simulasi)',
              );
            }
          }),
          child: const Text('Simulasi status petugas/admin (demo saja)'),
        ),
    ]),
  );

  Future<void> _openMedicalAttachment(String value) async {
    SupabaseStorageService? storage;
    try {
      final schemePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');
      Uri? uri;

      if (schemePattern.hasMatch(value)) {
        uri = Uri.tryParse(value);
        const firebaseStorageHosts = {
          'firebasestorage.googleapis.com',
          'storage.googleapis.com',
        };
        if (uri == null ||
            uri.scheme != 'https' ||
            !firebaseStorageHosts.contains(uri.host.toLowerCase()) ||
            uri.userInfo.isNotEmpty) {
          if (mounted) message('Host lampiran tidak diizinkan.');
          return;
        }
      } else {
        if (value.startsWith('/') || value.startsWith('//')) {
          if (mounted) message('Path lampiran tidak valid.');
          return;
        }

        final configuredSupabase = Uri.tryParse(AppConfig.current.supabaseUrl);
        final expectedHost = configuredSupabase?.scheme == 'https'
            ? configuredSupabase!.host.toLowerCase()
            : '';
        if (expectedHost.isEmpty) {
          if (mounted) message('Layanan lampiran belum tersedia.');
          return;
        }

        storage = SupabaseStorageService(
          tokenProvider: () async {
            final user = FirebaseAuth.instance.currentUser;
            if (user?.uid != widget.session.uid) return null;
            return user?.getIdToken();
          },
        );
        final result = await storage.getSignedUrl(path: value);
        uri = Uri.tryParse(result.signedUrl);
        if (result.path != value ||
            uri == null ||
            uri.scheme != 'https' ||
            uri.host.toLowerCase() != expectedHost ||
            uri.userInfo.isNotEmpty) {
          if (mounted) message('Alamat lampiran tidak valid.');
          return;
        }
      }

      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        message('Lampiran tidak dapat dibuka pada perangkat ini.');
      }
    } on StorageApiException catch (error) {
      if (!mounted) return;
      final text = switch (error.statusCode) {
        401 => 'Sesi masuk tidak tersedia. Masuk kembali lalu coba lagi.',
        403 => 'Anda tidak memiliki izin untuk membuka lampiran ini.',
        404 => 'Lampiran tidak ditemukan.',
        _ => 'Lampiran gagal dibuka. Periksa koneksi lalu coba lagi.',
      };
      message(text);
    } catch (_) {
      if (mounted) {
        message('Lampiran gagal dibuka. Periksa koneksi lalu coba lagi.');
      }
    } finally {
      storage?.dispose();
    }
  }

  Widget records() {
    if (demo) {
      return page('Rekam Medis & Hasil Lab', [
        const Text('Contoh rekam medis sintetis'),
        for (final o in orders.where(
          (o) => o.status == 'completed' && !o.package.isPharmacy,
        ))
          ListTile(
            title: Text('Catatan simulasi: ${o.package.name}'),
            subtitle: Text(o.id),
            onTap: () => open(
              page('Rekam Tindakan Demo', [
                Text(o.package.name),
                const Text(
                  'Kunjungan selesai dalam simulasi. Tidak ada hasil pemeriksaan klinis nyata.',
                ),
              ]),
            ),
          ),
        const Divider(),
        ListTile(
          title: const Text('Catatan asuhan keperawatan (demo)'),
          onTap: () => open(
            page('Detail Catatan', [
              const Text(
                'Tekanan darah: 120/80 mmHg\nNadi: 78 bpm\nSuhu: 36,5 °C\nPernapasan: 18/menit\nSpO2: 98%\nCatatan: contoh data, bukan hasil pemeriksaan.',
              ),
            ]),
          ),
        ),
        ListTile(
          title: const Text('Evaluasi fisioterapi (demo)'),
          onTap: () => open(
            page('Detail Evaluasi', [
              const Text(
                'Catatan evaluasi sintetis; tidak untuk keputusan klinis.',
              ),
            ]),
          ),
        ),
        ListTile(
          title: const Text('Hasil lab (demo)'),
          subtitle: const Text('Lampiran sintetis untuk uji viewer'),
          onTap: () => open(
            page('Hasil Lab Demo', [
              Image.asset('assets/images/patient_demo_lab.png'),
              TextButton.icon(
                onPressed: () async {
                  try {
                    final bytes = await rootBundle.load(
                      'assets/images/patient_demo_lab.png',
                    );
                    await FilePicker.saveFile(
                      fileName: 'hasil_lab_DEMO.png',
                      bytes: bytes.buffer.asUint8List(
                        bytes.offsetInBytes,
                        bytes.lengthInBytes,
                      ),
                    );
                  } catch (_) {
                    if (mounted) {
                      message(
                        'Fitur simpan tidak tersedia pada perangkat ini.',
                      );
                    }
                  }
                },
                icon: const Icon(Icons.download),
                label: const Text('Unduh contoh gambar'),
              ),
            ]),
          ),
        ),
      ]);
    }
    return live(
      'Rekam Medis & Hasil Lab',
      repository.patientDocuments('medical_records'),
      (rows) => listBody(
        rows.isEmpty
            ? [const Text('Belum ada rekam medis')]
            : [
                for (final row in rows)
                  ListTile(
                    title: Text('${row['record_type'] ?? 'Catatan medis'}'),
                    subtitle: Text('${row['staff_name'] ?? ''}'),
                    onTap: () => open(
                      page('Detail Rekam Medis', [
                        Text('${row['clinical_notes'] ?? ''}'),
                        if (row['vital_signs'] is Map)
                          for (final entry
                              in (row['vital_signs'] as Map).entries)
                            Text('${entry.key}: ${entry.value ?? '-'}'),
                        if (row['attachment_urls'] is List)
                          for (final path in row['attachment_urls'] as List)
                            TextButton(
                              onPressed: () => _openMedicalAttachment('$path'),
                              child: const Text(
                                'Buka / unduh lampiran melalui browser',
                              ),
                            ),
                      ]),
                    ),
                  ),
              ],
      ),
    );
  }

  Widget notificationPage() => demo
      ? page('Notifikasi', [
          if (notices.isEmpty) const EmptyPatientNotifications(),
          for (final n in notices) PatientNotificationCard(message: n),
        ])
      : ValueListenableBuilder<Map<String, String>>(
          valueListenable: notificationInbox.notices,
          builder: (context, messages, _) => page('Notifikasi', [
            if (messages.isEmpty)
              const EmptyPatientNotifications()
            else
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Text(
                  'Ada ${messages.length} notifikasi',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            for (final item in messages.entries)
              PatientNotificationCard(
                message: item.value,
                onTap: () => open(realOrder(item.key)),
              ),
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                backgroundColor: AppColors.white,
                minimumSize: const Size(48, 52),
                padding: const EdgeInsets.all(AppSpacing.sm),
                side: const BorderSide(color: AppColors.primary),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                ),
              ),
              onPressed: () async {
                try {
                  final settings = await FirebaseMessaging.instance
                      .requestPermission();

                  if (context.mounted) {
                    final isAllowed =
                        settings.authorizationStatus ==
                            AuthorizationStatus.authorized ||
                        settings.authorizationStatus ==
                            AuthorizationStatus.provisional;

                    showMessage(
                      context,
                      isAllowed
                          ? 'Izin notifikasi telah diaktifkan.'
                          : 'Silakan izinkan notifikasi melalui pengaturan perangkat.',
                    );
                  }
                } catch (_) {
                  if (context.mounted) {
                    showMessage(
                      context,
                      'Notifikasi belum tersedia pada perangkat ini.',
                    );
                  }
                }
              },
              icon: const Icon(Icons.notifications_active_outlined),
              label: const Text('Aktifkan notifikasi'),
            ),
          ]),
        );

  Widget profilePage() {
    Widget profile(
      _ProfileValues values,
      Future<void> Function(_ProfileValues) save,
    ) => PatientProfileContent(
      demo: demo,
      emailVerified: demo
          ? null
          : FirebaseAuth.instance.currentUser?.emailVerified,
      name: values.name,
      phone: values.phone,
      rm: values.rm,
      gender: values.gender,
      birth: values.birth,
      onAddresses: () => open(addressPage()),
      onRecords: () => open(records()),
      onNotifications: () => open(notificationPage()),
      onEdit: () async {
        final result = await Navigator.of(context).push<_ProfileValues>(
          MaterialPageRoute(
            builder: (_) => _ProfileEditor(initial: values, demo: demo),
          ),
        );
        if (result != null && mounted) await save(result);
      },
    );

    if (!demo) {
      return live('Profil Pasien', repository.profile(), (row) {
        final fullName = '${row?['full_name'] ?? name}';
        final phoneNumber = '${row?['phone_number'] ?? phone}';
        final noRm = row == null ? rm : (row['no_rm_rs']?.toString() ?? '');
        final rawGender = row?['gender'] as String?;
        final genderLabel = rawGender == 'L'
            ? 'Laki-laki'
            : rawGender == 'P'
            ? 'Perempuan'
            : 'Tidak diisi';
        final birthTs = row?['birth_date'];
        final birthDate = birthTs is Timestamp ? birthTs.toDate() : null;
        return listBody([
          profile(
            _ProfileValues(fullName, phoneNumber, noRm, genderLabel, birthDate),
            (result) async {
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
            },
          ),
        ]);
      });
    }
    return StatefulBuilder(
      builder: (context, update) => page('Profil Pasien', [
        profile(_ProfileValues(name, phone, rm, gender, birth), (result) async {
          if (context.mounted) {
            update(() {
              name = result.name;
              phone = result.phone;
              rm = result.rm;
              gender = result.gender;
              birth = result.birth;
            });
          }
        }),
      ]),
    );
  }
}

T? firstOrNull<T>(Iterable<T> values) => values.isEmpty ? null : values.first;
String? requiredText(String? value) =>
    value == null || value.trim().isEmpty ? 'Wajib diisi' : null;
void showMessage(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

class _PrescriptionRecoveryCard extends StatefulWidget {
  const _PrescriptionRecoveryCard({
    required this.bookingId,
    required this.path,
    required this.repository,
  });

  final String bookingId;
  final String path;
  final PatientPortalRepository repository;

  @override
  State<_PrescriptionRecoveryCard> createState() =>
      _PrescriptionRecoveryCardState();
}

class _PrescriptionRecoveryCardState extends State<_PrescriptionRecoveryCard> {
  late Future<bool> _status;
  String? _fileName;
  Uint8List? _bytes;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _status = widget.repository.prescriptionObjectExists(
      bookingId: widget.bookingId,
      path: widget.path,
    );
  }

  Future<void> _retry() async {
    if (_uploading || _bytes == null) return;
    setState(() => _uploading = true);
    try {
      await widget.repository.retryPrescriptionUpload(
        bookingId: widget.bookingId,
        bytes: _bytes!,
      );
      if (!mounted) return;
      setState(() => _status = Future<bool>.value(true));
      showMessage(context, 'Resep berhasil diunggah ke pesanan yang sama.');
    } on StorageApiException catch (error) {
      if (!mounted) return;
      final message = error.statusCode == 409
          ? 'File berbeda dari file retry sebelumnya. Pilih file resep asli untuk melanjutkan.'
          : 'Upload resep gagal. Periksa koneksi lalu coba lagi.';
      showMessage(context, message);
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'Upload resep gagal. Periksa file lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _status,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const ListTile(
          leading: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          title: Text('Memeriksa status unggahan resep'),
        );
      }
      if (snapshot.hasError) {
        return const Text('Status upload resep belum dapat diperiksa.');
      }
      if (snapshot.data == true) {
        return const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.task_alt),
          title: Text('Resep sudah tersimpan'),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Upload resep belum selesai. Lanjutkan pada booking ini; jangan buat pesanan baru.',
          ),
          _AttachmentPicker(
            title: 'Pilih ulang file resep',
            requiredDocument: true,
            onFileChanged: (name, bytes) => setState(() {
              _fileName = name;
              _bytes = bytes;
            }),
          ),
          FilledButton(
            onPressed: _uploading || _fileName == null || _bytes == null
                ? null
                : _retry,
            child: _uploading
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Lanjutkan upload resep'),
          ),
        ],
      );
    },
  );
}

class _AddressEditor extends StatefulWidget {
  const _AddressEditor({this.initial, required this.onSave});
  final Future<void> Function(PatientAddress) onSave;
  final PatientAddress? initial;
  @override
  State<_AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<_AddressEditor> {
  final key = GlobalKey<FormState>();
  late final label = TextEditingController(text: widget.initial?.label ?? '');
  final fields = GlobalKey<AddressFieldsState>();
  late final hospital = LatLng(
    AppConfig.current.hospitalLatitude,
    AppConfig.current.hospitalLongitude,
  );
  late final location = AddressLocation(
    hospital: hospital,
    saved: widget.initial == null
        ? null
        : LatLng(widget.initial!.latitude, widget.initial!.longitude),
  );
  final controller = MapController();
  bool mapReady = false, finding = false;
  bool searchingAddress = false;

  @override
  void dispose() {
    label.dispose();
    controller.dispose();
    super.dispose();
  }

  void select(LatLng value) {
    setState(() => location.select(value));
    if (mapReady) controller.move(value, 15);
  }

  Future<void> searchAddress() async {
    final form = fields.currentState;
    if (finding || form == null || !form.ready) return;
    final query = addressQuery(
      street: form.street.text,
      number: form.number.text,
      postal: form.postal.text,
      regions: form.selected,
    );
    if (query == null ||
        form.street.text.trim() == widget.initial?.fullAddress.trim()) {
      showMessage(
        context,
        'Lengkapi wilayah, kode pos, nama jalan dan nomor rumah. Gunakan hanya alamat uji tanpa data pribadi.',
      );
      return;
    }
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Periksa alamat uji'),
        content: Text(
          'Alamat berikut akan dikirim ke layanan lokasi perangkat. '
          'Jangan gunakan alamat pasien, nama, nomor HP, patokan pribadi atau informasi medis.\n\n$query',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Cari lokasi'),
          ),
        ],
      ),
    );
    if (!mounted || approved != true) return;
    searchingAddress = true;
    try {
      await locate(
        () => lookupAddress(query),
        'Lokasi tidak ditemukan atau layanan tidak tersedia. Pilih pin secara manual.',
      );
    } finally {
      searchingAddress = false;
    }
  }

  Future<LatLng> gps() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw StateError('Aktifkan layanan lokasi');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw StateError('Izin lokasi tidak diberikan');
    }
    final result = await Geolocator.getCurrentPosition().timeout(
      const Duration(seconds: 20),
    );
    return LatLng(result.latitude, result.longitude);
  }

  Future<void> locate(Future<LatLng> Function() lookup, String failure) async {
    if (finding) return;
    setState(() => finding = true);
    try {
      final updated = await location.locate(lookup);
      if (updated && mounted && mapReady) controller.move(location.point!, 15);
    } catch (_) {
      if (mounted) showMessage(context, failure);
    } finally {
      if (mounted) setState(() => finding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final config = AppConfig.current;
    final point = location.point;
    final distance = point == null
        ? null
        : distanceKm(
            config.hospitalLatitude,
            config.hospitalLongitude,
            point.latitude,
            point.longitude,
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initial == null ? 'Tambah alamat' : 'Edit alamat'),
      ),
      body: SafeArea(
        child: Form(
          key: key,
          child: SingleChildScrollView(
            padding: AppSpacing.pagePadding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusInput),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      SizedBox(width: AppSpacing.xs),
                      Expanded(
                        child: Text(
                          'Mode demo. Jangan masukkan alamat pasien asli. Peta menggunakan OpenStreetMap; jarak garis lurus, bukan jarak jalan.',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                CustomTextField(
                  controller: label,
                  label: 'Label alamat',
                  prefixIcon: Icons.label_outline_rounded,
                  validator: requiredText,
                ),
                const SizedBox(height: 12),
                AddressFields(
                  key: fields,
                  initial: widget.initial?.fullAddress,
                  onLocationChanged: () => setState(location.clear),
                ),
                const SizedBox(height: 12),
                if (supportsAddressSearch)
                  TextButton.icon(
                    onPressed: finding ? null : searchAddress,
                    icon: const Icon(Icons.search_rounded),
                    label: Text(
                      searchingAddress ? 'Mencari lokasi...' : 'Cari lokasi',
                    ),
                  ),
                SizedBox(
                  height: 260,
                  child: FlutterMap(
                    mapController: controller,
                    options: MapOptions(
                      initialCenter: point ?? hospital,
                      initialZoom: 14,
                      onMapReady: () => mapReady = true,
                      onTap: (_, value) => select(value),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'com.karitascare.app',
                      ),
                      if (point != null)
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: point,
                              width: 44,
                              height: 44,
                              child: const Icon(
                                Icons.location_on,
                                color: Colors.red,
                                size: 40,
                              ),
                            ),
                          ],
                        ),
                      const Align(
                        alignment: Alignment.bottomRight,
                        child: ColoredBox(
                          color: Colors.white,
                          child: Text(
                            '© OpenStreetMap contributors',
                            style: TextStyle(fontSize: 10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: finding
                      ? null
                      : () => locate(
                          gps,
                          'GPS tidak tersedia. Pilih pin secara manual.',
                        ),
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    finding && !searchingAddress
                        ? 'Mencari lokasi...'
                        : 'Gunakan lokasi saat ini',
                  ),
                ),
                if (point != null && distance != null) ...[
                  Text(
                    'Koordinat: ${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                  ),
                  Text(
                    'Jarak: ${distance.toStringAsFixed(2)} km / batas demo ${config.defaultMaxServiceRadiusKm} km',
                  ),
                  if (distance > config.defaultMaxServiceRadiusKm)
                    const Text(
                      'Di luar radius layanan demo. Alamat boleh disimpan, tetapi booking diblokir.',
                      style: TextStyle(color: Colors.red),
                    ),
                  OutlinedButton.icon(
                    onPressed: location.confirmed
                        ? null
                        : () => setState(location.confirm),
                    icon: Icon(
                      location.confirmed
                          ? Icons.check_circle
                          : Icons.location_on_outlined,
                    ),
                    label: Text(
                      location.confirmed
                          ? 'Titik lokasi dikonfirmasi'
                          : 'Konfirmasi titik lokasi',
                    ),
                  ),
                ] else
                  const Text('Ketuk peta untuk menetapkan lokasi.'),
                const SizedBox(height: 12),
                AddressSaveButton(
                  editing: widget.initial != null,
                  onSave: widget.onSave,
                  validate: () {
                    final form = fields.currentState!;
                    if (!key.currentState!.validate() || !form.ready) {
                      return null;
                    }
                    if (point == null ||
                        !location.confirmed ||
                        point != location.point) {
                      showMessage(
                        context,
                        'Pilih dan konfirmasi titik lokasi dahulu.',
                      );
                      return null;
                    }
                    return PatientAddress(
                      label.text.trim(),
                      form.fullAddress,
                      point.latitude,
                      point.longitude,
                      district: form.district,
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 75,
        maxWidth: 1600,
      );
      if (image == null) return;
      if (await image.length() > 10 * 1024 * 1024) {
        throw StateError('File terlalu besar');
      }
      final bytes = await image.readAsBytes();
      if (mounted) {
        setState(() {
          name = image.name;
          preview = bytes;
        });
        _notify(name, bytes);
      }
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'Foto tidak dapat dibuka. Gunakan file maksimal 10 MB.',
        );
      }
    }
  }

  Future<void> file() async {
    try {
      final selected = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (selected == null) return;
      final fileSize = await selected.length();
      if (fileSize == null || fileSize > 10 * 1024 * 1024) {
        throw StateError('Ukuran file tidak valid atau terlalu besar');
      }
      final bytes = await selected.readAsBytes();
      final isPdf = selected.extension?.toLowerCase() == 'pdf';
      if (mounted) {
        setState(() {
          name = selected.name;
          preview = isPdf ? null : bytes;
        });
        _notify(name, bytes);
      }
    } catch (_) {
      if (mounted) {
        showMessage(context, 'File tidak dapat dibuka. Maksimal 10 MB.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ImageUploadBox(
        title: widget.title,
        subtitle: 'Format PDF/JPG/PNG, maksimal 10 MB.',
        isRequired: widget.requiredDocument,
        selectedFileName: name,
        onPickCamera: () => photo(ImageSource.camera),
        onPickGallery: () => photo(ImageSource.gallery),
        onRemove: () {
          setState(() {
            name = null;
            preview = null;
          });
          _notify(null, null);
        },
      ),
      TextButton.icon(
        onPressed: file,
        icon: const Icon(Icons.attach_file),
        label: const Text('Pilih file PDF / gambar'),
      ),
      if (preview != null)
        Image.memory(
          preview!,
          height: 140,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) =>
              const Text('Pratinjau gambar gagal dibuka'),
        ),
    ],
  );
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({
    required this.package,
    required this.addresses,
    required this.activeAddress,
    required this.onAddresses,
    required this.onCheckout,
  });
  final PatientPackage package;
  final List<PatientAddress> addresses;
  final int activeAddress;
  final Future<void> Function() onAddresses;
  final Future<void> Function(
    PatientAddress,
    DateTime,
    String,
    String,
    PharmacySelection?,
  )
  onCheckout;
  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  final key = GlobalKey<FormState>();
  late int selected = widget.activeAddress;
  final notes = TextEditingController();
  final Map<String, int> _itemQty = {};
  DateTime? schedule;
  String? document;
  @override
  void dispose() {
    notes.dispose();
    super.dispose();
  }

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
  Widget build(BuildContext context) {
    final p = widget.package;
    final a = widget.addresses.isEmpty
        ? null
        : widget.addresses[selected
              .clamp(0, widget.addresses.length - 1)
              .toInt()];
    final config = AppConfig.current;
    final distance = a == null
        ? null
        : distanceKm(
            config.hospitalLatitude,
            config.hospitalLongitude,
            a.latitude,
            a.longitude,
          );
    return Scaffold(
      appBar: AppBar(title: const Text('Form Booking')),
      body: SafeArea(
        child: Form(
          key: key,
          child: ListView(
            padding: AppSpacing.pagePadding,
            children: [
              const Text(
                'SIMULASI • Jangan masukkan keluhan, resep, atau identitas pasien asli.',
              ),
              Text(p.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (widget.addresses.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: selected
                      .clamp(0, widget.addresses.length - 1)
                      .toInt(),
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Alamat kunjungan',
                  ),
                  items: [
                    for (var i = 0; i < widget.addresses.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          widget.addresses[i].label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => selected = v!),
                ),
              TextButton(
                onPressed: () async {
                  await widget.onAddresses();
                  if (mounted) setState(() {});
                },
                child: const Text('Kelola alamat'),
              ),
              if (distance != null)
                Text('Jarak garis lurus: ${distance.toStringAsFixed(2)} km'),
              if (distance != null &&
                  distance > config.defaultMaxServiceRadiusKm)
                const Text(
                  'Di luar radius layanan demo',
                  style: TextStyle(color: Colors.red),
                ),
              if (p.isPharmacy && distance != null)
                Text(
                  'Estimasi ongkir demo: ${rupiah(shippingCost(distance, config.defaultPharmacyRatePerKm))}',
                ),
              if (!p.isPharmacy)
                DateTimePickerField(
                  label: 'Tanggal & jam kunjungan',
                  value: schedule,
                  pickTime: true,
                  firstDate: DateTime(
                    DateTime.now().year,
                    DateTime.now().month,
                    DateTime.now().day,
                  ),
                  onChanged: (v) => setState(() => schedule = v),
                ),
              if (!(p.isPharmacy &&
                  resolvePharmacyPatientType(p.id) == 'umum')) ...[
                const SizedBox(height: 12),
                CustomTextField(
                  controller: notes,
                  label: p.isOtc
                      ? 'Daftar kebutuhan obat / alkes OTC'
                      : 'Keluhan / catatan',
                  maxLines: 4,
                  validator: (p.isOtc && _itemQty.isEmpty)
                      ? requiredText
                      : null,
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
                  onChanged: (v) => setState(() => document = v),
                ),
              ],
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Lanjut ke checkout',
                onPressed: () async {
                  if (!key.currentState!.validate()) return;
                  if (a == null || distance == null) {
                    showMessage(context, 'Pilih alamat dahulu.');
                    return;
                  }
                  if (distance > config.defaultMaxServiceRadiusKm) {
                    showMessage(context, 'Alamat di luar radius layanan.');
                    return;
                  }
                  if (!p.isPharmacy &&
                      (schedule == null ||
                          !schedule!.isAfter(DateTime.now()))) {
                    showMessage(context, 'Pilih jadwal di masa mendatang.');
                    return;
                  }
                  if (p.needsDocument && document == null) {
                    showMessage(context, 'Dokumen wajib dilampirkan.');
                    return;
                  }
                  await widget.onCheckout(
                    a,
                    schedule ?? DateTime.now(),
                    _buildBookingNotes(p),
                    document ?? '',
                    p.isPharmacy
                        ? PharmacySelection(p, _itemQty, notes.text)
                        : null,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckoutPage extends StatefulWidget {
  final PharmacySelection? selection;
  final Map<String, String> preferences;
  const _CheckoutPage({
    required this.preferences,
    required this.selection,
    required this.package,
    required this.address,
    required this.scheduled,
    required this.notes,
    required this.documentName,
    required this.onSubmit,
  });
  final PatientPackage package;
  final PatientAddress address;
  final DateTime scheduled;
  final String notes, documentName;
  final ValueChanged<DemoBooking> onSubmit;
  @override
  State<_CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<_CheckoutPage> {
  bool voucher = false, submitted = false;
  String _method = 'cod';
  @override
  Widget build(BuildContext context) {
    final p = widget.package, config = AppConfig.current;
    final distance = distanceKm(
      config.hospitalLatitude,
      config.hospitalLongitude,
      widget.address.latitude,
      widget.address.longitude,
    );
    final shipping = p.isPharmacy
        ? shippingCost(distance, config.defaultPharmacyRatePerKm)
        : 0;
    final eligible = !p.isPharmacy && (p.price ?? 0) >= 100000;
    final discount = demoDiscount(p.price ?? 0, voucher && eligible);
    final total = p.price == null ? null : p.price! + shipping - discount;
    Future<void> submit() async {
      _PaymentResult? payment;
      if (!p.isPharmacy) {
        payment = await Navigator.of(context).push<_PaymentResult>(
          MaterialPageRoute(
            builder: (_) => _PaymentPage(total: total!, initialMethod: _method),
          ),
        );
        if (payment == null || !context.mounted) return;
      }
      if (!context.mounted) return;
      setState(() => submitted = true);
      final order = DemoBooking(
        id: 'DEMO-${DateTime.now().microsecondsSinceEpoch}',
        package: p,
        address: widget.address,
        scheduled: widget.scheduled,
        notes: widget.notes,
        documentName: widget.documentName,
        shipping: shipping,
        voucher: voucher,
        method: payment?.method ?? 'Belum dipilih',
        proofName: payment?.proofName,
        status: p.isPharmacy ? 'waiting_price' : 'pending_verification',
        servicePrice: p.isPharmacy
            ? widget.selection?.estimatedSubtotal
            : p.price,
      );
      if (p.isPharmacy) widget.preferences[order.id] = _method;
      widget.onSubmit(order);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Pesanan demo dibuat'),
          content: const Text(
            'Tidak ada transaksi dikirim ke RS. Lihat status melalui menu Pesanan.',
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
    }

    return ServiceCheckout(
      package: p,
      scheduled: widget.scheduled,
      address: widget.address,
      hospital: LatLng(config.hospitalLatitude, config.hospitalLongitude),
      document: widget.documentName,
      notes: widget.notes,
      summary: widget.selection == null
          ? null
          : PharmacySummary(
              selection: widget.selection!,
              shipping: shipping,
              discount: discount,
            ),
      serviceTotal: total,
      shipping: shipping,
      discount: discount,
      demo: true,
      busy: submitted,
      onSubmit: submit,
      method: _method,
      onMethod: (value) => setState(() => _method = value),
      promos: [
        if (!p.isPharmacy)
          Card(
            child: ListTile(
              title: const Text('Voucher DEMO5 • 5%'),
              subtitle: const Text(
                'Minimal Rp 100.000; hanya layanan non-farmasi',
              ),
              trailing: Checkbox(
                value: voucher,
                onChanged: eligible
                    ? (v) => setState(() => voucher = v ?? false)
                    : null,
              ),
              onTap: eligible ? () => setState(() => voucher = !voucher) : null,
            ),
          ),
      ],
    );
  }
}

class _PaymentResult {
  const _PaymentResult(this.method, this.proofName);
  final String method;
  final String? proofName;
}

class _PaymentPage extends StatefulWidget {
  const _PaymentPage({required this.total, required this.initialMethod});
  final String initialMethod;
  final int total;
  @override
  State<_PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<_PaymentPage> {
  late String method = widget.initialMethod.toUpperCase();
  String? proof;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Metode Pembayaran')),
    body: SafeArea(
      child: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          const Text('SIMULASI — tidak ada pembayaran nyata.'),
          Text('Nominal: ${rupiah(widget.total)}'),
          CheckoutPaymentCards(
            method: method.toLowerCase(),
            onChanged: (value) => setState(() => method = value.toUpperCase()),
          ),
          if (method == 'COD')
            const Text(
              'Pada layanan nyata, bayar tunai kepada petugas/kurir saat tiba. Demo tidak menagih uang.',
            )
          else ...[
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.qr_code_2, size: 64),
                    Text('PLACEHOLDER QRIS — TIDAK DAPAT DIPINDAI'),
                    Text(
                      'Kode QRIS resmi belum terverifikasi. Jangan transfer uang.',
                    ),
                  ],
                ),
              ),
            ),
            _AttachmentPicker(
              title: 'Bukti pembayaran contoh',
              requiredDocument: true,
              onChanged: (v) => setState(() => proof = v),
            ),
          ],
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Konfirmasi simulasi',
            onPressed: () {
              if (method == 'QRIS' && proof == null) {
                showMessage(context, 'Lampirkan bukti contoh.');
                return;
              }
              Navigator.pop(
                context,
                _PaymentResult(method, method == 'QRIS' ? proof : null),
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _ProfileValues {
  const _ProfileValues(this.name, this.phone, this.rm, this.gender, this.birth);
  final String name, phone, rm, gender;
  final DateTime? birth;
}

class _ProfileEditor extends StatefulWidget {
  const _ProfileEditor({required this.initial, required this.demo});
  final _ProfileValues initial;
  final bool demo;

  @override
  State<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends State<_ProfileEditor> {
  final key = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.initial.name);
  late final phone = TextEditingController(text: widget.initial.phone);
  late final rm = TextEditingController(text: widget.initial.rm);
  late String gender = widget.initial.gender;
  late DateTime? birth = widget.initial.birth;

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    rm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.demo ? 'Edit Profil Demo' : 'Edit Profil'),
    ),
    body: SafeArea(
      child: Form(
        key: key,
        child: SingleChildScrollView(
          padding: AppSpacing.pagePadding,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ProfilePanel(
                    child: Padding(
                      padding: AppSpacing.pagePadding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CustomTextField(
                            label: 'Nama lengkap',
                            prefixIcon: Icons.person_outline_rounded,
                            controller: name,
                            validator: requiredText,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          PhoneInputField(
                            controller: phone,
                            hint: '',
                            validator: (v) =>
                                v == null ||
                                    !RegExp(
                                      r'^(?:\+62|62|0)\d{8,13}$',
                                    ).hasMatch(v.trim())
                                ? 'Nomor HP tidak valid'
                                : null,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          CustomTextField(
                            label: 'No. RM RS (opsional)',
                            prefixIcon: Icons.badge_outlined,
                            controller: rm,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          DateTimePickerField(
                            label: 'Tanggal lahir',
                            value: birth,
                            lastDate: DateTime.now(),
                            onChanged: (v) => setState(() => birth = v),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const Text(
                            'Jenis kelamin',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: gender.isEmpty ? null : gender,
                            isExpanded: true,
                            isDense: false,
                            itemHeight: null,
                            icon: const Icon(
                              Icons.expand_more_rounded,
                              color: AppColors.primary,
                            ),
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                            ),
                            items: [
                              for (final value in [
                                'Laki-laki',
                                'Perempuan',
                                'Tidak diisi',
                              ])
                                DropdownMenuItem(
                                  value: value,
                                  child: Text(value),
                                ),
                            ],
                            onChanged: (v) => setState(() => gender = v ?? ''),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(48, 52),
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppSpacing.radiusButton,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text(
                      'Simpan profil',
                      textAlign: TextAlign.center,
                    ),
                    onPressed: () {
                      if (key.currentState!.validate()) {
                        Navigator.pop(
                          context,
                          _ProfileValues(
                            name.text.trim(),
                            phone.text.trim(),
                            rm.text.trim(),
                            gender,
                            birth,
                          ),
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _LiveBookingForm extends StatefulWidget {
  final Map<String, String> preferences;
  const _LiveBookingForm({
    required this.preferences,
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
  final _requestedItems = <String, PharmacyLine>{};

  void _updateItemQty(HospitalPharmacyItem item, int delta) {
    setState(() {
      final next = (_requestedItems[item.id]?.quantity ?? 0) + delta;
      if (next <= 0) {
        _requestedItems.remove(item.id);
      } else {
        _requestedItems[item.id] = PharmacyLine.fromSelection(item, next);
      }
    });
  }

  String _buildBookingNotes(PatientPackage p) {
    final lines = [
      if (p.isPharmacy)
        for (final line in _requestedItems.values)
          '${line.name} × ${line.quantity} ${line.unit}',
    ];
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
                      Text(
                        p.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      if (addresses.isNotEmpty)
                        DropdownButtonFormField<String>(
                          initialValue: activeAddr!.id,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Alamat kunjungan',
                          ),
                          items: [
                            for (final a in addresses)
                              DropdownMenuItem(
                                value: a.id,
                                child: Text(
                                  a.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) =>
                              setState(() => _selectedAddressId = v),
                        ),
                      TextButton(
                        onPressed: widget.onManageAddresses,
                        child: const Text('Kelola alamat'),
                      ),
                      if (distance != null)
                        Text(
                          'Jarak dari RS: ${distance.toStringAsFixed(2)} km',
                        ),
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
                          validator: (p.isOtc && _requestedItems.isEmpty)
                              ? requiredText
                              : null,
                        ),
                      ],
                      if (p.isPharmacy) ...[
                        const SizedBox(height: 12),
                        _PharmacyQuickPicker(
                          items: pharmacyItemsForPackage(p),
                          quantities: _requestedItems.map(
                            (id, line) => MapEntry(id, line.quantity),
                          ),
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
                            showMessage(
                              context,
                              'Pilih atau tambah alamat dahulu.',
                            );
                            return;
                          }
                          if (!withinRadius) {
                            showMessage(
                              context,
                              'Alamat di luar radius layanan.',
                            );
                            return;
                          }
                          if (!p.isPharmacy &&
                              (_schedule == null ||
                                  !_schedule!.isAfter(DateTime.now()))) {
                            showMessage(
                              context,
                              'Pilih jadwal di masa mendatang.',
                            );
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
                                preferences: widget.preferences,
                                selection: p.isPharmacy
                                    ? PharmacySelection.request(
                                        _requestedItems.values,
                                        requiresReview:
                                            p.needsDocument ||
                                            _docName != null ||
                                            _notes.text.trim().isNotEmpty,
                                      )
                                    : null,
                                package: p,
                                address: activeAddr!,
                                config: config,
                                distanceKmValue: distance,
                                scheduledAt: _schedule ?? DateTime.now(),
                                notes: _buildBookingNotes(p),
                                displayNotes: _notes.text.trim(),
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
  final PharmacySelection? selection;
  final Map<String, String> preferences;
  const _LiveCheckoutPage({
    required this.preferences,
    required this.selection,
    required this.package,
    required this.address,
    required this.config,
    required this.distanceKmValue,
    required this.scheduledAt,
    required this.notes,
    required this.displayNotes,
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
  final String displayNotes;
  final String? docName;
  final Uint8List? docBytes;
  final PatientPortalRepository repository;

  @override
  State<_LiveCheckoutPage> createState() => _LiveCheckoutPageState();
}

class _LiveCheckoutPageState extends State<_LiveCheckoutPage> {
  final _submission = CheckoutSubmission();
  late final _promos = widget.repository.watchActivePromos();
  PatientPromo? _selectedPromo;
  String _method = 'cod';
  String? _proofName;
  Uint8List? _proofBytes;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    final locked = _submitting || _submission.awaitingSubmission;
    final p = widget.package;
    final shipping = p.isPharmacy
        ? shippingCost(widget.distanceKmValue, widget.config.pharmacyRatePerKm)
        : 0;
    final subtotal = p.price ?? 0;
    final discount = (!p.isPharmacy && _selectedPromo != null)
        ? _selectedPromo!.computeDiscount(subtotal, p.category)
        : 0;
    final total = p.isPharmacy ? null : (subtotal + shipping - discount);

    Future<void> submit() async {
      if (_submitting) return;
      setState(() => _submitting = true);
      try {
        await _submission.submit(
          qris: !p.isPharmacy && _method == 'qris',
          proofName: _proofName,
          proofBytes: _proofBytes,
          requiresPrescription: p.needsDocument,
          prescriptionName: widget.docName,
          prescriptionBytes: widget.docBytes,
          create: () async {
            final id = await widget.repository.createBooking(
              package: p,
              address: widget.address,
              scheduledAt: widget.scheduledAt,
              patientNotes: widget.notes,
              prescriptionFileName: widget.docName,
              prescriptionBytes: widget.docBytes,
              promo: _selectedPromo,
              paymentMethod: _method,
              pharmacyItems: widget.selection?.lines ?? const <PharmacyLine>[],
            );
            if (p.isPharmacy) widget.preferences[id] = _method;
            return id;
          },
          attach: (id, proof) => widget.repository.submitQrisPaymentProof(
            bookingId: id,
            amount: total!,
            fileName: proof.name,
            bytes: proof.bytes,
          ),
          attachPrescription: (id, prescription) => widget.repository
              .retryPrescriptionUpload(bookingId: id, bytes: prescription.bytes)
              .then((_) {}),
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
          showMessage(
            context,
            checkoutError(
              e,
              awaitingProof: _submission.awaitingProof,
              awaitingPrescription: _submission.awaitingPrescription,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _submitting = false);
      }
    }

    Widget checkout(List<PatientPromo> promos) => ServiceCheckout(
      package: p,
      scheduled: widget.scheduledAt,
      address: widget.address,
      hospital: LatLng(
        widget.config.hospitalLatitude,
        widget.config.hospitalLongitude,
      ),
      document: widget.docName,
      notes: widget.displayNotes,
      summary: widget.selection == null
          ? null
          : PharmacySummary(
              selection: widget.selection!,
              shipping: shipping,
              discount: discount,
            ),
      serviceTotal: total,
      shipping: shipping,
      discount: discount,
      demo: false,
      busy: _submitting,
      qrisAvailable: widget.config.hospitalQrisImageUrl.trim().isNotEmpty,
      retry: _submission.awaitingProof || _submission.awaitingPrescription,
      retryLabel: _submission.awaitingPrescription
          ? 'Kirim ulang resep'
          : 'Kirim ulang bukti QRIS',
      onSubmit: submit,
      method: _method,
      onMethod: locked
          ? null
          : (value) => setState(() {
              _method = value;
              if (value == 'cod') {
                _proofName = null;
                _proofBytes = null;
              }
            }),
      proof: p.isPharmacy || _method != 'qris'
          ? null
          : Column(
              children: [
                if (widget.config.hospitalQrisImageUrl.trim().isEmpty)
                  const Text('QRIS RS belum tersedia. Silakan pilih COD.')
                else
                  _HospitalQrisImage(
                    path: widget.config.hospitalQrisImageUrl,
                    uid: widget.repository.uid,
                  ),
                _AttachmentPicker(
                  title: 'Bukti Pembayaran QRIS',
                  requiredDocument: _submission.awaitingProof,
                  onFileChanged: (n, b) => setState(() {
                    _proofName = n;
                    _proofBytes = b;
                  }),
                ),
              ],
            ),
      promos: [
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
              onTap: locked
                  ? null
                  : () => setState(() {
                      _selectedPromo = _selectedPromo?.id == promo.id
                          ? null
                          : promo;
                    }),
            ),
          ),
      ],
    );
    if (p.isPharmacy) return checkout(const []);
    return StreamBuilder<List<PatientPromo>>(
      stream: _promos,
      builder: (context, snapshot) => checkout(
        (snapshot.data ?? const <PatientPromo>[])
            .where((pr) => pr.isEligibleFor(subtotal, p.category))
            .toList(),
      ),
    );
  }
}

class _HospitalQrisImage extends StatefulWidget {
  const _HospitalQrisImage({required this.path, required this.uid});

  final String path;
  final String uid;

  @override
  State<_HospitalQrisImage> createState() => _HospitalQrisImageState();
}

class _HospitalQrisImageState extends State<_HospitalQrisImage> {
  late final Future<String> _signedUrl = _loadSignedUrl();

  Future<String> _loadSignedUrl() async {
    final storage = SupabaseStorageService(
      tokenProvider: () async {
        final user = FirebaseAuth.instance.currentUser;
        if (user?.uid != widget.uid) return null;
        return user?.getIdToken();
      },
    );
    try {
      final result = await storage.getSignedUrl(path: widget.path);
      final configuredHost = Uri.tryParse(
        AppConfig.current.supabaseUrl,
      )?.host.toLowerCase();
      final uri = Uri.tryParse(result.signedUrl);
      if (result.path != widget.path ||
          configuredHost == null ||
          configuredHost.isEmpty ||
          uri == null ||
          uri.scheme != 'https' ||
          uri.host.toLowerCase() != configuredHost ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException('Alamat QRIS tidak valid.');
      }
      return result.signedUrl;
    } finally {
      storage.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _signedUrl,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            'Gambar QRIS gagal dimuat. Periksa koneksi atau pilih COD.',
          ),
        );
      }
      if (!snapshot.hasData) {
        return const SizedBox(
          height: 180,
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return Image.network(
        snapshot.data!,
        height: 180,
        errorBuilder: (context, error, stackTrace) => const Text(
          'Gambar QRIS gagal dimuat. Periksa koneksi atau pilih COD.',
        ),
      );
    },
  );
}

class _LivePaymentPage extends StatefulWidget {
  final String initialMethod;
  const _LivePaymentPage({
    required this.initialMethod,
    required this.bookingId,
    this.pharmacyPricing,
    required this.total,
    required this.repository,
  });

  final String bookingId;
  final Map? pharmacyPricing;
  final int total;
  final PatientPortalRepository repository;

  @override
  State<_LivePaymentPage> createState() => _LivePaymentPageState();
}

class _LivePaymentPageState extends State<_LivePaymentPage> {
  late final _items = widget.repository.pharmacyItems(widget.bookingId);
  late final _config = widget.repository.loadGlobalConfig();
  late String _method = widget.initialMethod;
  String? _proofName;
  Uint8List? _proofBytes;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PatientGlobalConfig>(
      future: _config,
      builder: (context, configSnap) {
        if (!configSnap.hasData && !configSnap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Pembayaran Tagihan')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final config =
            configSnap.data ??
            PatientGlobalConfig(
              hospitalName: AppConfig.current.hospitalName,
              hospitalAddress: '',
              hospitalLatitude: AppConfig.current.hospitalLatitude,
              hospitalLongitude: AppConfig.current.hospitalLongitude,
              maxServiceRadiusKm: AppConfig.current.defaultMaxServiceRadiusKm,
              pharmacyRatePerKm: AppConfig.current.defaultPharmacyRatePerKm,
              emergencyPhone: AppConfig.current.emergencyPhone,
              infoPhone: AppConfig.current.infoPhone,
            );
        final qrisAvailable = config.hospitalQrisImageUrl.trim().isNotEmpty;
        return Scaffold(
          appBar: AppBar(title: const Text('Pembayaran Tagihan')),
          body: SafeArea(
            child: ListView(
              padding: AppSpacing.pagePadding,
              children: [
                if (widget.pharmacyPricing case final pricing?)
                  VerifiedPharmacyBill(pricing: pricing, items: _items)
                else
                  Text(
                    'Total Tagihan: ${rupiah(widget.total)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                const SizedBox(height: 12),
                CheckoutPaymentCards(
                  method: _method,
                  qrisAvailable: qrisAvailable,
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() {
                          _method = value;
                          if (value == 'cod') {
                            _proofName = null;
                            _proofBytes = null;
                          }
                        }),
                ),
                if (_method == 'qris')
                  if (qrisAvailable) ...[
                    _HospitalQrisImage(
                      path: config.hospitalQrisImageUrl,
                      uid: widget.repository.uid,
                    ),
                    _AttachmentPicker(
                      title: 'Upload Bukti Pembayaran QRIS',
                      requiredDocument: true,
                      onFileChanged: (n, b) => setState(() {
                        _proofName = n;
                        _proofBytes = b;
                      }),
                    ),
                  ] else
                    const Text(
                      'QRIS RS belum tersedia. Pilih COD untuk melanjutkan.',
                    ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Konfirmasi Pembayaran',
                  isLoading: _submitting,
                  onPressed:
                      _submitting || (_method == 'qris' && !qrisAvailable)
                      ? null
                      : () async {
                          if (_submitting) return;
                          if (_method == 'qris' &&
                              (_proofName == null || _proofBytes == null)) {
                            showMessage(
                              context,
                              'Lampirkan bukti pembayaran QRIS.',
                            );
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
                              await widget.repository
                                  .selectCodPaymentForBooking(
                                    bookingId: widget.bookingId,
                                    amount: widget.total,
                                  );
                            }
                            if (context.mounted) {
                              showMessage(
                                context,
                                'Informasi pembayaran diperbarui.',
                              );
                              Navigator.pop(context);
                            }
                          } catch (e) {
                            if (context.mounted) {
                              showMessage(
                                context,
                                checkoutError(e, payment: true),
                              );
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
      },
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
