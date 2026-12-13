/// Status satu titik kandang: gunung terdekat, level resmi, jarak, radius, zona.
/// Dibuat dari respons SIGAP API `/api/status` atau dari data cadangan di aplikasi.
class KandangStatus {
  final String volcanoCode;
  final String volcanoName;
  final double volcanoLat;
  final double volcanoLng;

  /// Level resmi MAGMA (1-4). Tidak pernah diubah oleh simulasi.
  final int officialLevel;
  final double distanceKm;

  /// Jarak bahaya (km) dari rekomendasi resmi. null = tidak terbaca.
  final double? radiusKm;
  final bool? inRadius;

  /// Titik di dalam kawasan rawan bencana gunung api (my-location). null = tidak diketahui.
  final bool? inZone;
  final String? zoneRemark;

  /// Tingkat Kawasan Rawan Bencana (1-3) dari my-location. null = di luar KRB / tidak diketahui.
  final int? krbLevel;

  /// Catatan pemodelan sementara (volcano_advisory). BUKAN KRB, tampil sebagai catatan saja.
  final String? advisoryRemark;

  /// Kerentanan gerakan tanah dari PVMBG apa adanya, mis. "Tinggi".
  final String? groundLevel;
  final String? groundRemark;
  final String? recommendation;
  final String? reportDate;

  /// Isi laporan aktivitas resmi apa adanya (SIGAP tidak menafsirkan arah).
  final String? activity;
  final String? wind;
  final List<String> quakes;
  final String? reportPeriod;
  final String? dangerSector;
  final DateTime fetchedAt;

  /// Server mengirim data lama karena MAGMA tidak terjangkau.
  final bool stale;

  /// Dihitung dari data cadangan bawaan aplikasi, bukan dari server.
  final bool fromFallback;

  const KandangStatus({
    required this.volcanoCode,
    required this.volcanoName,
    required this.volcanoLat,
    required this.volcanoLng,
    required this.officialLevel,
    required this.distanceKm,
    this.radiusKm,
    this.inRadius,
    this.inZone,
    this.zoneRemark,
    this.krbLevel,
    this.advisoryRemark,
    this.groundLevel,
    this.groundRemark,
    this.recommendation,
    this.reportDate,
    this.activity,
    this.wind,
    this.quakes = const [],
    this.reportPeriod,
    this.dangerSector,
    required this.fetchedAt,
    this.stale = false,
    this.fromFallback = false,
  });

  static double? _d(Object? v) => v is num ? v.toDouble() : null;

  /// Respons utuh `{data, meta}` dari `/api/status`. Mengembalikan null jika
  /// tidak ada gunung api dalam jangkauan.
  static KandangStatus? fromApi(Map<String, dynamic> body) {
    Map<String, dynamic>? m(Object? o) => o is Map ? Map<String, dynamic>.from(o) : null;
    final data = m(body['data']);
    final meta = m(body['meta']) ?? const <String, dynamic>{};
    final v = m(data?['volcano']);
    if (data == null || v == null) return null;
    final report = m(data['report']);
    final zone = m(data['zone']);
    final vz = m(zone?['volcano_zone']);
    final gm = m(zone?['ground_movement']);
    final adv = m(zone?['volcano_advisory']);
    return KandangStatus(
      volcanoCode: v['code'] as String,
      volcanoName: v['name'] as String,
      volcanoLat: _d(v['lat'])!,
      volcanoLng: _d(v['lng'])!,
      officialLevel: (data['official_level'] ?? v['level'] ?? 1) as int,
      distanceKm: _d(data['distance_km']) ?? _d(v['distance_km']) ?? 0,
      radiusKm: _d(report?['danger_distance_km']) ?? _d(data['radius_km']),
      inRadius: data['in_radius'] as bool?,
      inZone: data['in_volcano_zone'] as bool?,
      zoneRemark: vz?['remark'] as String?,
      krbLevel: (vz?['krb_level'] as num?)?.toInt(),
      advisoryRemark: adv?['remark'] as String?,
      groundLevel: gm?['level'] as String?,
      groundRemark: gm?['remark'] as String?,
      recommendation: report?['recommendation'] as String?,
      reportDate: report?['report_date'] as String?,
      activity: report?['activity'] as String?,
      wind: report?['wind'] as String?,
      quakes: [for (final q in (report?['quakes'] as List?) ?? const []) '$q'],
      reportPeriod: report?['report_period'] as String?,
      dangerSector: report?['danger_sector'] as String?,
      fetchedAt: DateTime.tryParse('${meta['fetched_at']}') ?? DateTime.now(),
      stale: meta['stale'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'volcanoCode': volcanoCode,
        'volcanoName': volcanoName,
        'volcanoLat': volcanoLat,
        'volcanoLng': volcanoLng,
        'officialLevel': officialLevel,
        'distanceKm': distanceKm,
        'radiusKm': radiusKm,
        'inRadius': inRadius,
        'inZone': inZone,
        'zoneRemark': zoneRemark,
        'krbLevel': krbLevel,
        'advisoryRemark': advisoryRemark,
        'groundLevel': groundLevel,
        'groundRemark': groundRemark,
        'recommendation': recommendation,
        'reportDate': reportDate,
        'activity': activity,
        'wind': wind,
        'quakes': quakes,
        'reportPeriod': reportPeriod,
        'dangerSector': dangerSector,
        'fetchedAt': fetchedAt.toIso8601String(),
        'stale': stale,
        'fromFallback': fromFallback,
      };

  factory KandangStatus.fromJson(Map<String, dynamic> j) => KandangStatus(
        volcanoCode: j['volcanoCode'] as String,
        volcanoName: j['volcanoName'] as String,
        volcanoLat: _d(j['volcanoLat'])!,
        volcanoLng: _d(j['volcanoLng'])!,
        officialLevel: j['officialLevel'] as int,
        distanceKm: _d(j['distanceKm'])!,
        radiusKm: _d(j['radiusKm']),
        inRadius: j['inRadius'] as bool?,
        inZone: j['inZone'] as bool?,
        zoneRemark: j['zoneRemark'] as String?,
        krbLevel: (j['krbLevel'] as num?)?.toInt(),
        advisoryRemark: j['advisoryRemark'] as String?,
        groundLevel: j['groundLevel'] as String?,
        groundRemark: j['groundRemark'] as String?,
        recommendation: j['recommendation'] as String?,
        reportDate: j['reportDate'] as String?,
        activity: j['activity'] as String?,
        wind: j['wind'] as String?,
        quakes: [for (final q in (j['quakes'] as List?) ?? const []) '$q'],
        reportPeriod: j['reportPeriod'] as String?,
        dangerSector: j['dangerSector'] as String?,
        fetchedAt: DateTime.parse(j['fetchedAt'] as String),
        stale: j['stale'] == true,
        fromFallback: j['fromFallback'] == true,
      );
}
