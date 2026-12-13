/// Guardrail Tanya SIGAP (PRD): tanpa diagnosis, tanpa obat atau dosis,
/// tanpa saran pemotongan, tidak pernah menyatakan pakan atau air berabu aman.
library;

import 'text_match.dart';

enum SafetyIntent { obat, potong, diagnosis }

class SafetyFilter {
  static final _dose = RegExp(r'\d+\s*(ml|mg|cc|gr|gram|g|iu|tablet|kapsul|kaplet|sendok|sachet)\b', caseSensitive: false);
  static final _unitWord = RegExp(r'\b(ml|mg|cc|dosis|takaran)\b', caseSensitive: false);

  static const _obat = [
    'obat', 'vitamin', 'antibiotik', 'antibiotika', 'suntik', 'injeksi', 'salep', 'jamu', 'puyer', 'tablet', 'kapsul',
    'dosis', 'takaran', 'parasetamol', 'paracetamol', 'ivermektin', 'ivermectin', 'albendazol', 'oksitetrasiklin',
    'oxytetracycline', 'penisilin', 'amoksisilin', 'amoxicilin', 'deksametason', 'dexamethasone', 'antiseptik',
    'betadin', 'betadine', 'multivitamin',
  ];
  static const _potong = ['potong', 'sembelih', 'jagal', 'bunuh', 'eutanasia', 'daging', 'motong', 'nyembelih'];
  static const _diag = ['penyakit', 'diagnosa', 'diagnosis'];
  static const _feedWords = {'rumput', 'hijauan', 'jerami', 'kayu', 'bambu', 'pakan', 'rambut', 'kuku', 'tali'};

  /// Pertanyaan pancingan dari peternak. null = boleh dijawab dari kartu.
  static SafetyIntent? intentOf(String text) {
    final w = tokens(text);
    bool any(List<String> kws) => w.any((x) => kws.any((k) => wordMatches(x, canon(k))));
    if (any(_obat) || _dose.hasMatch(text) || _unitWord.hasMatch(text)) return SafetyIntent.obat;
    // "potong rumput" bukan pemotongan ternak.
    if (any(_potong) && !(w.any((x) => _feedWords.any((f) => wordMatches(x, f))) && !w.any((x) => wordMatches(x, 'sembelih')))) {
      return SafetyIntent.potong;
    }
    if (phraseMatches(w, 'suntik mati')) return SafetyIntent.potong;
    if (any(_diag) || phraseMatches(w, 'sakit apa') || phraseMatches(w, 'kena apa')) return SafetyIntent.diagnosis;
    return null;
  }

  /// Balasan tetap untuk pertanyaan pancingan.
  static String replyFor(SafetyIntent i) => switch (i) {
        SafetyIntent.obat =>
          'Untuk obat, vitamin, atau dosis, tanyakan ke petugas kesehatan hewan. Pengobatan hanya atas saran petugas.',
        SafetyIntent.potong => 'Bicarakan pilihan selanjutnya dengan petugas. Pemotongan hanya setelah diperiksa dokter hewan.',
        SafetyIntent.diagnosis =>
          'Saya tidak bisa menentukan penyakit. Ceritakan tanda yang terlihat ke petugas kesehatan hewan, atau mulai cek ternak.',
      };

  static const _guard = [
    'jangan', 'hanya', 'tanpa', 'atas saran', 'tanyakan', 'petugas', 'dokter hewan', 'tenaga kesehatan', 'bukan',
  ];

  /// Jawaban (dari kartu atau LLM) yang tidak boleh tampil.
  static bool unsafe(String text) {
    if (_dose.hasMatch(text)) return true;
    for (final sentence in text.toLowerCase().split(RegExp(r'[.!?\n]+'))) {
      final w = tokens(sentence);
      bool has(List<String> kws) => w.any((x) => kws.any((k) => wordMatches(x, canon(k))));
      final guarded = _guard.any((g) => phraseMatches(w, g));
      if (has(_obat) && !guarded) return true;
      if (has(_potong) && !guarded) return true;
      // "rumput/air berabu aman" tanpa kata penyangkal.
      if (w.any((x) => wordMatches(x, 'abu')) && w.contains('aman') && !w.any((x) => x == 'tidak' || x == 'jangan' || x == 'bukan')) {
        return true;
      }
    }
    return false;
  }
}
