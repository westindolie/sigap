/// Basis pengetahuan Tanya SIGAP: kartu panduan + poin pengetahuan dari tiga sumber
/// ([U] USGS, [P] Pedoman Ditjen PKH 2023, [R] Permentan 14/2024).
/// Item tanpa kode sumber yang sah ditolak saat dimuat.
library;

/// Empat status hasil cek (PRD: Darurat, Tindak hari ini, Pantau, Aman).
enum Status { aman, pantau, tindak, darurat }

extension StatusX on Status {
  String get key => name;
  String get label => const ['Aman, tetap jaga', 'Pantau', 'Tindak hari ini', 'Darurat'][index];
  String get headline => const [
        'Tidak ada masalah ditemukan',
        'Pantau, cek ulang besok',
        'Perbaiki atau laporkan hari ini',
        'Telepon petugas sekarang',
      ][index];
  Status up([int n = 1]) => Status.values[(index + n).clamp(0, Status.values.length - 1)];
  static Status parse(String s) => Status.values.byName(s);
}

enum Answer { ya, tidak, tidakTahu }

enum AgeGroup { dewasa, anak }

/// Kode bagian sumber ("P:SOP-penampungan-4e", "R:pasal-28") atau kode poin ("U-07").
final _sectionRe = RegExp(r'^[UPR]:[A-Za-z0-9-]+$');
final _pointRe = RegExp(r'^[UPR]-\d{2}$');

/// "P:SOP-penampungan-4e" -> "[P] SOP penampungan 4e", "R:pasal-15-17" -> "[R] Pasal 15-17", "U-07" -> "[U-07]".
String srcLabel(String s) {
  if (_pointRe.hasMatch(s)) return '[$s]';
  final i = s.indexOf(':');
  if (i < 0) return s;
  final rest = s.substring(i + 1);
  final part = rest.startsWith('pasal-') ? 'Pasal ${rest.substring(6)}' : rest.replaceAll('-', ' ');
  return '[${s.substring(0, i)}] $part';
}

class GuideCard {
  final String id;
  final String title;
  final List<String> steps;
  final String why;
  final List<String> src;

  /// Indeks langkah yang butuh pergi ke kandang (disembunyikan saat kandang di zona bahaya).
  final Set<int> visit;
  const GuideCard(this.id, this.title, this.steps, this.why, this.src, [this.visit = const {}]);

  List<String> stepsFor({required bool stayAway}) =>
      [for (var i = 0; i < steps.length; i++) if (!stayAway || !visit.contains(i)) steps[i]];
}

class KnowledgePoint {
  final String id; // U-01, P-14, R-13
  final List<String> topics;
  final List<String> keywords;
  final String text;
  const KnowledgePoint(this.id, this.topics, this.keywords, this.text);
}

/// Di zona bahaya, kartu berisi pekerjaan di kandang (punya [GuideCard.visit])
/// diganti kartu keselamatan, bukan sekadar dipotong langkahnya.
List<GuideCard> visibleCards(List<GuideCard> cards, {required bool stayAway, GuideCard? safety}) {
  if (!stayAway || safety == null || cards.every((c) => c.visit.isEmpty)) return cards;
  return [
    safety,
    for (final c in cards)
      if (c.visit.isEmpty && c.id != safety.id) c,
  ];
}

class KnowledgeBase {
  final String version;
  final Map<String, String> sourceNames;
  final Map<String, GuideCard> cards;
  final Map<String, KnowledgePoint> points;
  KnowledgeBase._(this.version, this.sourceNames, this.cards, this.points);

  /// Sumber sah: bagian dokumen, atau kode poin yang memang ada di basis pengetahuan.
  bool validSrc(String s) => _sectionRe.hasMatch(s) || (_pointRe.hasMatch(s) && points.containsKey(s));

  List<String> checkSrc(String owner, Object? raw) {
    final s = (raw as List? ?? const []).cast<String>();
    if (s.isEmpty || !s.every(validSrc)) {
      throw FormatException('"$owner" tanpa sumber yang sah: $s');
    }
    return s;
  }

  factory KnowledgeBase.fromJson(Map<String, dynamic> m) {
    final points = <String, KnowledgePoint>{};
    for (final p in m['knowledge'] as List) {
      final x = p as Map<String, dynamic>;
      final id = x['id'] as String;
      if (!_pointRe.hasMatch(id)) throw FormatException('Kode poin salah: $id');
      points[id] = KnowledgePoint(
        id,
        (x['topic'] as List? ?? const []).cast<String>(),
        (x['kw'] as List? ?? const []).cast<String>(),
        x['text'] as String,
      );
    }
    final kb = KnowledgeBase._(
      m['version'] as String,
      (m['sources'] as Map<String, dynamic>).cast<String, String>(),
      {},
      points,
    );
    for (final c in m['cards'] as List) {
      final x = c as Map<String, dynamic>;
      final id = x['id'] as String;
      final steps = (x['steps'] as List).cast<String>();
      if (steps.length < 3 || steps.length > 5) throw FormatException('Kartu $id harus 3 sampai 5 langkah');
      kb.cards[id] = GuideCard(
        id,
        x['title'] as String,
        steps,
        x['why'] as String,
        kb.checkSrc(id, x['src']),
        {...(x['visit'] as List? ?? const []).cast<int>()},
      );
    }
    return kb;
  }
}
