import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../core/config.dart';

/// Lokasi hanya dipakai saat aplikasi terbuka (tanpa izin lokasi latar belakang).
class LocationService {
  StreamSubscription<Position>? _sub;
  Position? last;

  Future<bool> hasPermission() async {
    try {
      final p = await Geolocator.checkPermission();
      return p == LocationPermission.always || p == LocationPermission.whileInUse;
    } catch (_) {
      return false; // perangkat tanpa layanan lokasi
    }
  }

  /// Minta izin lokasi. true jika diizinkan.
  Future<bool> requestPermission() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      return p == LocationPermission.always || p == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Posisi sekarang, atau null jika izin ditolak / GPS mati / timeout.
  Future<Position?> current() async {
    try {
      if (!await requestPermission()) return null;
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return last = p;
    } catch (_) {
      return null;
    }
  }

  bool get watching => _sub != null;

  /// Pantau posisi tiap 50 m.
  Future<void> watch(void Function(Position) onMove) async {
    if (_sub != null) return;
    if (!await hasPermission()) return;
    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: Config.gpsDistanceFilterM,
      ),
    ).listen((p) {
      last = p;
      onMove(p);
    }, onError: (_) {});
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
  }
}
