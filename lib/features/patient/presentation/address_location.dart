import 'package:latlong2/latlong.dart';

/// Keeps the map's initial center separate from a patient-selected point.
class AddressLocation {
  AddressLocation({LatLng? saved, required LatLng hospital}) {
    // Legacy addresses without coordinates use the hospital as a fallback.
    if (saved != null && valid(saved) && saved != hospital) {
      point = saved;
    }
  }

  LatLng? point;
  bool confirmed = false;
  int _revision = 0;

  static bool valid(LatLng value) =>
      value.latitude.abs() <= 90 &&
      value.longitude.abs() <= 180 &&
      (value.latitude != 0 || value.longitude != 0);

  void clear() {
    _revision++;
    confirmed = false;
    point = null;
  }

  void select(LatLng value) {
    clear();
    if (valid(value)) point = value;
  }

  void confirm() => confirmed = point != null;

  // A manual pin or address edit supersedes a pending location request.
  Future<bool> locate(Future<LatLng> Function() lookup) async {
    clear();
    final revision = _revision;
    try {
      final result = await lookup();
      if (_revision != revision) return false;
      if (!valid(result)) throw StateError('Koordinat tidak valid');
      select(result);
      return true;
    } catch (_) {
      if (_revision != revision) return false;
      rethrow;
    }
  }
}
