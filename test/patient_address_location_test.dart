import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:karitascare/features/patient/presentation/address_geocoding.dart';
import 'package:karitascare/features/patient/domain/patient_models.dart';
import 'package:karitascare/features/patient/presentation/address_location.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const hospital = LatLng(-9.4281, 119.2422);
  const pin = LatLng(-9.4381, 119.2422);

  const regions = [
    'Nusa Tenggara Timur',
    'Kabupaten Sumba Barat Daya',
    'Kota Tambolaka',
    'Waitabula',
  ];
  String? query({String street = 'Jalan Contoh', String number = '12A'}) =>
      addressQuery(
        street: street,
        number: number,
        postal: '87254',
        regions: regions,
      );

  test('Hanya alamat terstruktur digunakan dalam pencarian', () {
    expect(
      query(),
      'Jalan Contoh No. 12A, Waitabula, Kota Tambolaka, '
      'Kabupaten Sumba Barat Daya, Nusa Tenggara Timur, 87254, Indonesia',
    );
    expect(query(street: 'Jalan Contoh\nPatokan: contoh'), isNull);
    expect(query(street: 'Jalan Contoh 0800-0000-0000'), isNull);
    expect(query(number: '08000000000'), isNull);
    expect(
      addressQuery(
        street: 'Jalan Contoh',
        number: '1',
        postal: '87254',
        regions: [...regions.take(3), null],
      ),
      isNull,
    );
  });

  test('Pencarian mengisi pin tetapi menunggu konfirmasi pasien', () async {
    final location = AddressLocation(hospital: hospital);
    final request = query()!;
    final sent = <String>[];
    Future<LatLng> search() => lookupAddress(
      request,
      search: (text) async {
        sent.add(text);
        return [
          geo.Location(
            latitude: pin.latitude,
            longitude: pin.longitude,
            timestamp: DateTime.utc(2026),
          ),
        ];
      },
    );
    expect(sent, isEmpty);
    expect(await location.locate(search), isTrue);
    expect(sent, [request]);
    expect(location.point, pin);
    expect(location.confirmed, isFalse);
    location.confirm();
    expect(location.confirmed, isTrue);
  });

  test(
    'Hasil kosong tidak memakai titik lama dan pin manual tetap berfungsi',
    () async {
      final location = AddressLocation(hospital: hospital, saved: pin)
        ..confirm();
      await expectLater(
        location.locate(() => lookupAddress(query()!, search: (_) async => [])),
        throwsStateError,
      );
      expect(location.point, isNull);
      expect(location.confirmed, isFalse);
      location.select(pin);
      location.confirm();
      expect(location.confirmed, isTrue);
    },
  );

  test('Pusat peta dan koordinat kosong bukan pin pasien', () {
    for (final saved in [null, hospital, const LatLng(0, 0)]) {
      final location = AddressLocation(hospital: hospital, saved: saved);
      location.confirm();
      expect(location.point, isNull);
      expect(location.confirmed, isFalse);
    }
  });

  test('Perubahan titik atau alamat memerlukan konfirmasi ulang', () async {
    final location = AddressLocation(hospital: hospital, saved: pin);
    expect(location.point, pin);
    location.confirm();
    expect(location.confirmed, isTrue);
    expect(await location.locate(() async => pin), isTrue);
    expect(location.confirmed, isFalse);
    final point = location.point!;
    expect(
      distanceKm(
        hospital.latitude,
        hospital.longitude,
        point.latitude,
        point.longitude,
      ),
      closeTo(1.112, .001),
    );
    location.confirm();
    location.clear();
    expect(location.point, isNull);
    expect(location.confirmed, isFalse);
  });

  test(
    'Hasil terlambat tidak menimpa pin manual atau perubahan alamat',
    () async {
      final location = AddressLocation(hospital: hospital);
      for (final manual in [true, false]) {
        final result = Completer<LatLng>();
        final pending = location.locate(() => result.future);
        if (manual) {
          location.select(pin);
        } else {
          location.clear();
        }
        result.complete(hospital);
        expect(await pending, isFalse);
        expect(location.point, manual ? pin : null);
      }
    },
  );

  test(
    'Koordinat tidak valid tidak menghasilkan titik terkonfirmasi',
    () async {
      final location = AddressLocation(hospital: hospital, saved: pin)
        ..confirm();
      await expectLater(
        location.locate(() async => const LatLng(0, 0)),
        throwsStateError,
      );
      expect(location.point, isNull);
      expect(location.confirmed, isFalse);
    },
  );
}
