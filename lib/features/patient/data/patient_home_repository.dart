/// Temporary home data contract. Replace with Eva's patient-scoped repository
/// after the address, promotion and booking contracts are confirmed.
class PatientHomeData {
  const PatientHomeData({this.addresses = const [], this.promo, this.promoBadge, this.booking, this.addressesAvailable = true, this.promoAvailable = true, this.loading = false});

  final bool addressesAvailable, promoAvailable, loading;
  final List<String> addresses;
  final String? promo;
  final String? promoBadge;
  final PatientBookingSummary? booking;
}

class PatientBookingSummary {
  const PatientBookingSummary({required this.service, required this.status});
  final String service;
  final String status;
}

abstract class PatientHomeRepository {
  Future<PatientHomeData> load();
}

/// Synthetic data only, never shown to a real authenticated patient.
class DemoPatientHomeRepository implements PatientHomeRepository {
  const DemoPatientHomeRepository();

  @override
  Future<PatientHomeData> load() async => const PatientHomeData(
    addresses: ['Rumah (contoh)', 'Alamat keluarga (contoh)'],
    promo: 'Contoh promo layanan — bukan penawaran resmi',
    promoBadge: 'DEMO 5%',
    booking: PatientBookingSummary(
      service: 'Home Care Keperawatan (contoh)',
      status: 'Menunggu verifikasi',
    ),
  );
}

/// Explicit unavailable state, rather than pretending a real patient has no orders.
class UnavailablePatientHomeRepository implements PatientHomeRepository {
  const UnavailablePatientHomeRepository();

  @override
  Future<PatientHomeData> load() async =>
      throw StateError('Integrasi data pasien belum tersedia.');
}
