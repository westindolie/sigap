import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/geo.dart';
import 'models/kandang_status.dart';
import 'models/shelter.dart';

/// Hasil pencarian status satu titik.
class StatusLookup {
  final KandangStatus? status;

  /// Pesan untuk pengguna jika titik tidak bisa dipakai (tidak ada gunung, di luar Indonesia).
  final String? problem;

  /// true jika server tidak terjangkau (status, bila ada, berasal dari data cadangan).
  final bool offline;
  const StatusLookup({this.status, this.problem, this.offline = false});
}

/// Ringkasan abu vulkanik terbaru (VONA) untuk panduan hujan abu.
class AshInfo {
  final String colorCode;
  /// Tinggi abu DI ATAS PUNCAK (meter), sesuai teks VONA.
  final int? ashHeightM;
  final String? direction;
  final DateTime issued;
  const AshInfo(this.colorCode, this.ashHeightM, this.direction, this.issued);
}

/// Gempa terbaru dari BMKG (PRD API Cadangan). Tidak pernah mengubah keputusan kandang.
class QuakeInfo {
  final double magnitude;
  final double? depthKm;
  final double? distanceKm;
  final String region;
  final String? felt;
  final DateTime? time;
  const QuakeInfo(this.magnitude, this.depthKm, this.distanceKm, this.region, this.felt, this.time);

  static QuakeInfo? fromApi(Map<String, dynamic> body) => fromMap(body['data']);

  static QuakeInfo? fromMap(Object? d) {
    if (d is! Map<String, dynamic> || d['magnitude'] is! num) return null;
    return QuakeInfo(
      (d['magnitude'] as num).toDouble(),
      (d['depth_km'] as num?)?.toDouble(),
      (d['distance_km'] as num?)?.toDouble(),
      '${d['region'] ?? ''}',
      d['felt'] as String?,
      DateTime.tryParse('${d['time']}'),
    );
  }
}

/// Peringatan dini cuaca BMKG yang berlaku di titik kandang.
class WeatherWarning {
  final String headline;
  final String description;
  final DateTime? expires;
  const WeatherWarning(this.headline, this.description, this.expires);
}

/// Laporan mingguan Smithsonian/USGS (bahasa Inggris), catatan konteks saja.
class WeeklyNote {
  final String headline;
  final String text;
  const WeeklyNote(this.headline, this.text);
}

/// Ambil laporan untuk satu gunung dari WeeklyVolcanoCAP.xml. Nama MAGMA "Lewotobi Laki-laki" cocok dengan "Lewotobi".
WeeklyNote? parseWeekly(String xml, String volcanoName) {
  String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  String? tag(String b, String t) {
    final m = RegExp('<$t>([\\s\\S]*?)</$t>').firstMatch(b);
    return m?.group(1)?.replaceAll('&amp;', '&').replaceAll('&quot;', '"').replaceAll('&#39;', "'").trim();
  }

  final n = norm(volcanoName);
  if (n.isEmpty) return null;
  WeeklyNote? loose;
  for (final b in xml.split('<info>').skip(1)) {
    final name = RegExp(r'Volcano Name</valueName>\s*<value>([^<]+)').firstMatch(b)?.group(1) ?? '';
    final v = norm(name);
    final h = tag(b, 'headline'), d = tag(b, 'description');
    if (h == null || d == null || v.isEmpty) continue;
    if (v == n) return WeeklyNote(h, d);
    if (v.length >= 4 && n.startsWith(v)) loose ??= WeeklyNote(h, d);
  }
  return loose;
}

/// Semua data MAGMA lewat SIGAP API, dengan data cadangan bawaan aplikasi
/// jika server tidak terjangkau dan HP belum punya cache.
class MagmaRepository {
  final ApiClient api;
  MagmaRepository(this.api);

  List<Map<String, dynamic>>? _fallback;
  DateTime? _fallbackAt;
  List<Shelter>? _shelters;
  final _ash = <String, (DateTime, AshInfo?)>{};

  Future<StatusLookup> lookup(double lat, double lng) async {
    if (!Config.inIndonesia(lat, lng)) {
      return const StatusLookup(problem: 'Pilih titik di wilayah Indonesia');
    }
    try {
      final body = await api.status(lat, lng);
      final s = KandangStatus.fromApi(body);
      if (s == null) {
        return const StatusLookup(problem: 'Tidak ada gunung api dalam 30 km dari titik ini');
      }
      return StatusLookup(status: s);
    } on ApiException catch (e) {
      if (!e.network) return StatusLookup(problem: e.message);
      final f = await fallbackStatus(lat, lng);
      return StatusLookup(
        status: f,
        offline: true,
        problem: f == null ? 'Server tidak terjangkau' : null,
      );
    }
  }

  /// Hitung status dari salinan data MAGMA bawaan aplikasi (assets/fallback.json).
  /// Zona (my-location) tidak tersedia di sini, jadi hanya jarak dan radius yang dipakai.
  Future<KandangStatus?> fallbackStatus(double lat, double lng) async {
    await _loadFallback();
    Map<String, dynamic>? best;
    double bestD = double.infinity;
    for (final v in _fallback!) {
      final d = haversineKm(lat, lng, (v['lat'] as num).toDouble(), (v['lng'] as num).toDouble());
      if (d < bestD) {
        bestD = d;
        best = v;
      }
    }
    if (best == null || bestD > Config.maxVolcanoKm) return null;
    final rec = best['recommendation'] as String?;
    final radius = (best['danger_km'] as num?)?.toDouble() ?? dangerDistanceKm(rec);
    return KandangStatus(
      volcanoCode: best['code'] as String,
      volcanoName: best['name'] as String,
      volcanoLat: (best['lat'] as num).toDouble(),
      volcanoLng: (best['lng'] as num).toDouble(),
      officialLevel: best['level'] as int,
      distanceKm: double.parse(bestD.toStringAsFixed(1)),
      radiusKm: radius,
      inRadius: radius == null ? null : bestD <= radius,
      inZone: null,
      recommendation: rec,
      reportDate: best['report_date'] as String?,
      fetchedAt: _fallbackAt!,
      stale: true,
      fromFallback: true,
    );
  }

  Future<void> _loadFallback() async {
    if (_fallback != null) return;
    final j = jsonDecode(await rootBundle.loadString('assets/fallback.json')) as Map<String, dynamic>;
    _fallback = (j['volcanoes'] as List).cast<Map<String, dynamic>>();
    _fallbackAt = DateTime.parse(j['fetched_at'] as String);
  }

  Future<List<Shelter>> shelters() async {
    if (_shelters != null) return _shelters!;
    final j = jsonDecode(await rootBundle.loadString('assets/shelters.json')) as Map<String, dynamic>;
    return _shelters = [
      for (final s in (j['penampungan'] as List)) Shelter.fromJson(s as Map<String, dynamic>),
    ];
  }

  (DateTime, QuakeInfo?)? _quake;
  String? _quakeKey;

  final _near = <String, (DateTime, List<QuakeInfo>)>{};
  final _warn = <String, (DateTime, List<WeatherWarning>)>{};
  final _weekly = <String, (DateTime, WeeklyNote?)>{};

  /// Gempa BMKG (M5+ dan dirasakan) dalam 150 km, cache 15 menit. Kosong = tidak ada / tak terjangkau.
  Future<List<QuakeInfo>> nearQuakes(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    final c = _near[key];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 15)) return c.$2;
    try {
      final list = [
        for (final x in ((await api.recentQuakes(lat, lng))['data'] as List?) ?? const []) QuakeInfo.fromMap(x),
      ].whereType<QuakeInfo>().toList();
      _near[key] = (DateTime.now(), list);
      return list;
    } on ApiException {
      return c?.$2 ?? const [];
    }
  }

  /// Peringatan dini cuaca BMKG di titik kandang, cache 15 menit.
  Future<List<WeatherWarning>> warnings(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(3)},${lng.toStringAsFixed(3)}';
    final c = _warn[key];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 15)) {
      return c.$2.where((w) => w.expires == null || w.expires!.isAfter(DateTime.now())).toList();
    }
    try {
      final list = [
        for (final x in ((await api.warnings(lat, lng))['data'] as List?) ?? const [])
          if (x is Map<String, dynamic> && x['headline'] != null)
            WeatherWarning('${x['headline']}', '${x['description'] ?? ''}', DateTime.tryParse('${x['expires']}')?.toLocal()),
      ];
      _warn[key] = (DateTime.now(), list);
      return list;
    } on ApiException {
      return const [];
    }
  }

  /// Laporan mingguan Smithsonian/USGS untuk gunung ini, cache 24 jam. null = tidak ada.
  Future<WeeklyNote?> weekly(String volcanoName) async {
    final c = _weekly[volcanoName];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(hours: 24)) return c.$2;
    try {
      final w = parseWeekly(await api.text('https://volcano.si.edu/news/WeeklyVolcanoCAP.xml'), volcanoName);
      _weekly[volcanoName] = (DateTime.now(), w);
      return w;
    } on ApiException {
      return c?.$2;
    }
  }

  /// Gempa terbaru BMKG, cache 5 menit. null = tidak terjangkau (kartu disembunyikan).
  Future<QuakeInfo?> latestQuake(double lat, double lng) async {
    final key = '${lat.toStringAsFixed(2)},${lng.toStringAsFixed(2)}';
    final c = _quake;
    if (c != null && _quakeKey == key && DateTime.now().difference(c.$1) < const Duration(minutes: 5)) return c.$2;
    try {
      final q = QuakeInfo.fromApi(await api.latestQuake(lat, lng));
      _quake = (DateTime.now(), q);
      _quakeKey = key;
      return q;
    } on ApiException {
      return _quakeKey == key ? c?.$2 : null;
    }
  }

  /// VONA 7 hari terakhir, cache 1 jam. null = tidak ada abu atau tidak terjangkau.
  Future<AshInfo?> recentAsh(String code) async {
    final c = _ash[code];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(hours: 1)) return c.$2;
    AshInfo? info;
    try {
      final body = await api.vona(code);
      final list = (body['data'] as List?) ?? const [];
      if (list.isNotEmpty) {
        final v = list.first as Map<String, dynamic>;
        info = AshInfo(
          '${v['color_code'] ?? ''}',
          (v['ash_height_above_summit_m'] as num?)?.toInt(),
          v['ash_direction'] as String?,
          DateTime.tryParse('${v['issued_utc']}') ?? DateTime.now(),
        );
      }
    } on ApiException {
      return c?.$2;
    }
    _ash[code] = (DateTime.now(), info);
    return info;
  }
}
