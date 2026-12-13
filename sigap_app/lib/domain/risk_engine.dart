import '../data/models/kandang_status.dart';

/// Empat keputusan SIGAP, urut dari paling ringan.
enum Decision { aman, bersiap, pindahkan, tinggalkan }

extension DecisionX on Decision {
  String get label => const ['AMAN', 'BERSIAP', 'PINDAHKAN', 'TINGGALKAN'][index];
  int get severity => index;

  static Decision? parse(String? s) {
    for (final d in Decision.values) {
      if (d.label == s) return d;
    }
    return null;
  }
}

const levelNames = {1: 'Normal', 2: 'Waspada', 3: 'Siaga', 4: 'Awas'};
const levelRoman = {1: 'I', 2: 'II', 3: 'III', 4: 'IV'};

/// Tabel keputusan PRD. inRadius/inZone null = tidak diketahui, diperlakukan "tidak".
Decision decide(int level, bool? inRadius, bool? inZone) {
  final r = inRadius == true, z = inZone == true;
  switch (level) {
    case 2:
      return r || z ? Decision.bersiap : Decision.aman;
    case 3:
      if (r) return Decision.pindahkan;
      if (z) return Decision.bersiap;
      // Data radius dan zona sama-sama tidak diketahui: gagal ke arah aman.
      return inRadius == null && inZone == null ? Decision.bersiap : Decision.aman;
    case 4:
      if (r) return Decision.tinggalkan;
      return z ? Decision.pindahkan : Decision.bersiap;
    default:
      return Decision.aman;
  }
}

/// Hasil akhir per kandang yang dipakai beranda, notifikasi, dan peringatan.
class RiskResult {
  final int kandangId;
  final KandangStatus status;
  final int level;
  final Decision decision;
  final bool isSimulated;

  const RiskResult({
    required this.kandangId,
    required this.status,
    required this.level,
    required this.decision,
    required this.isSimulated,
  });

  String get volcanoCode => status.volcanoCode;
  String get volcanoName => status.volcanoName;
  double get distanceKm => status.distanceKm;
  double? get radiusKm => status.radiusKm;
  bool? get inRadius => status.inRadius;
  bool? get inZone => status.inZone;
  String? get recommendationText => status.recommendation;
  DateTime get updatedAt => status.fetchedAt;
}

/// Gabungkan status (dari API atau cache) dengan mode simulasi.
/// Simulasi hanya menimpa level di memori; level resmi tidak pernah diubah.
RiskResult evaluate(int kandangId, KandangStatus s, {Map<String, int> simulated = const {}}) {
  final sim = simulated[s.volcanoCode];
  final level = sim ?? s.officialLevel;
  return RiskResult(
    kandangId: kandangId,
    status: s,
    level: level,
    decision: decide(level, s.inRadius, s.inZone),
    isSimulated: sim != null,
  );
}
