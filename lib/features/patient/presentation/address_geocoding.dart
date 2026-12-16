import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geo;
import 'package:latlong2/latlong.dart';

import 'address_location.dart';

bool get supportsAddressSearch =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

// Never pass the saved fullAddress, which may contain private directions.
String? addressQuery({
  required String street,
  required String number,
  required String postal,
  required List<String?> regions,
}) {
  final road = street.trim();
  final house = number.trim();
  if (regions.length != 4 ||
      regions.any((name) => name == null || name.isEmpty) ||
      !RegExp(r'^\d{5}$').hasMatch(postal.trim()) ||
      !RegExp(r"^[\p{L}0-9 .'\-]+$", unicode: true).hasMatch(road) ||
      RegExp(r'(?:\d[ .\-]*){7}').hasMatch(road) ||
      !RegExp(r'^[A-Za-z0-9 /.-]{1,12}$').hasMatch(house) ||
      !RegExp(r'\d').hasMatch(house) ||
      house.replaceAll(RegExp(r'\D'), '').length > 5) {
    return null;
  }
  return [
    '$road No. $house',
    ...regions.reversed,
    postal.trim(),
    'Indonesia',
  ].join(', ');
}

Future<LatLng> lookupAddress(
  String query, {
  Future<List<geo.Location>> Function(String) search = geo.locationFromAddress,
}) async {
  final matches = await search(query).timeout(const Duration(seconds: 20));
  for (final match in matches) {
    final point = LatLng(match.latitude, match.longitude);
    if (AddressLocation.valid(point)) return point;
  }
  throw StateError('Lokasi tidak ditemukan');
}
