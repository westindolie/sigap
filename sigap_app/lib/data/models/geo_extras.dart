import '../../core/config.dart';

/// Satu foto terbaru dari kamera PVMBG (CCTV, IRCAM, atau termal). Bukan video langsung.
class CameraFrame {
  final String id;
  final String sensor;
  final String? station;
  final DateTime? capturedAt;
  final String url;

  const CameraFrame({
    required this.id,
    required this.sensor,
    this.station,
    this.capturedAt,
    required this.url,
  });

  static CameraFrame? fromApi(Map<String, dynamic> j) {
    final id = j['id'], url = j['url'];
    if (id is! String || url is! String) return null;
    return CameraFrame(
      id: id,
      sensor: '${j['sensor'] ?? 'CCTV'}'.toUpperCase(),
      station: j['station'] as String?,
      capturedAt: DateTime.tryParse('${j['captured_at']}'),
      url: url,
    );
  }

  CameraFrame withCapturedAt(DateTime? t) =>
      CameraFrame(id: id, sensor: sensor, station: station, capturedAt: t, url: url);

  /// PRD: basi jika waktu ambil kosong atau lebih dari 60 menit.
  bool isStale([DateTime? now]) =>
      capturedAt == null ||
      (now ?? DateTime.now()).difference(capturedAt!) > const Duration(minutes: Config.cameraStaleMin);

  String get sensorLabel => switch (sensor) {
        'IRCAM' => 'Kamera inframerah',
        'THERMAL' => 'Kamera termal',
        _ => 'CCTV',
      };

  bool get isThermal => sensor == 'THERMAL' || sensor == 'IRCAM';

  Map<String, dynamic> toJson() => {
        'id': id,
        'sensor': sensor,
        'station': station,
        'captured_at': capturedAt?.toIso8601String(),
        'url': url,
      };

  factory CameraFrame.fromJson(Map<String, dynamic> j) => CameraFrame(
        id: j['id'] as String,
        sensor: j['sensor'] as String,
        station: j['station'] as String?,
        capturedAt: DateTime.tryParse('${j['captured_at']}'),
        url: j['url'] as String,
      );
}

/// Alamat foto lewat SIGAP API. Server foto MAGMA sering tidak terjangkau dari jaringan seluler,
/// jadi foto resmi itu diteruskan server kita (nama file sama, isi tidak diubah).
String cameraImageUrl(String url, String apiUrl) {
  final m = RegExp(r'^https://vsi\.esdm\.go\.id/outpost-hub/visual-images/render/([0-9_-]+\.jpg)$').firstMatch(url);
  return m == null ? url : '$apiUrl/api/visual-image/${m.group(1)}';
}

/// "diambil 12 menit lalu".
String agoText(DateTime? t, [DateTime? now]) {
  if (t == null) return 'waktu ambil tidak diketahui';
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return 'diambil baru saja';
  if (d.inMinutes < 60) return 'diambil ${d.inMinutes} menit lalu';
  if (d.inHours < 24) return 'diambil ${d.inHours} jam lalu';
  return 'diambil ${d.inDays} hari lalu';
}

/// Laporan tanggapan gerakan tanah PVMBG (ringkas, dari daftar).
class GroundReport {
  final String id;
  final String title;
  final DateTime? time;
  final double lat;
  final double lng;
  final String? district;
  final String? regency;
  final String? province;
  final String? url;

  const GroundReport({
    required this.id,
    required this.title,
    this.time,
    required this.lat,
    required this.lng,
    this.district,
    this.regency,
    this.province,
    this.url,
  });

  static GroundReport? fromApi(Map<String, dynamic> j) {
    final lat = j['lat'], lng = j['lng'];
    if (j['id'] is! String || lat is! num || lng is! num) return null;
    return GroundReport(
      id: j['id'] as String,
      title: '${j['title'] ?? 'Laporan gerakan tanah'}',
      time: DateTime.tryParse('${j['datetime']}'),
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      district: j['district'] as String?,
      regency: j['regency'] as String?,
      province: j['province'] as String?,
      url: j['url'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'datetime': time?.toIso8601String(),
        'lat': lat,
        'lng': lng,
        'district': district,
        'regency': regency,
        'province': province,
        'url': url,
      };

  /// Kecamatan dengan huruf awal kapital ("BATAHAN" -> "Batahan").
  String get place => titleCase(district ?? regency ?? province ?? '-');
}

/// Laporan gerakan tanah dekat salah satu kandang.
class NearGround {
  final GroundReport report;
  final int kandangId;
  final double distanceKm;
  const NearGround(this.report, this.kandangId, this.distanceKm);
}

/// Detail laporan (deskripsi, foto, rekomendasi) dalam bentuk teks biasa.
class GroundDetail {
  final String title;
  final DateTime? time;
  final String? reporter;
  final List<String> description;
  final List<String> photos;
  final List<String> recommendation;
  final String? url;
  const GroundDetail({
    required this.title,
    this.time,
    this.reporter,
    this.description = const [],
    this.photos = const [],
    this.recommendation = const [],
    this.url,
  });

  factory GroundDetail.fromApi(Map<String, dynamic> j) {
    List<String> ls(Object? o) => o is List ? [for (final x in o) if (x is String && x.trim().isNotEmpty) x] : const [];
    return GroundDetail(
      title: '${j['title'] ?? 'Laporan gerakan tanah'}',
      time: DateTime.tryParse('${j['datetime']}'),
      reporter: j['reporter'] as String?,
      description: ls(j['description']),
      photos: [for (final p in ls(j['photos'])) if (p.startsWith('https://')) p],
      recommendation: ls(j['recommendation']),
      url: j['url'] as String?,
    );
  }
}

String titleCase(String s) => s
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// Label tingkat KRB untuk kartu kandang.
String krbLabel(int? level, {bool? inZone}) {
  if (level != null && level >= 1 && level <= 3) return 'KRB ${const ['I', 'II', 'III'][level - 1]}';
  if (inZone == false) return 'Di luar KRB';
  return 'KRB tidak diketahui';
}

/// Kerentanan Menengah atau Tinggi mendapat checklist tanda bahaya longsor.
bool groundNeedsChecklist(String? level) {
  final l = (level ?? '').toLowerCase();
  return l.contains('tinggi') || l.contains('menengah');
}
