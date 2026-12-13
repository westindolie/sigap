import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/features/tanya_sigap/domain/chat_router.dart';
import 'package:sigap_app/features/tanya_sigap/domain/safety_filter.dart';

import 'load.dart';

void main() {
  final rules = loadRules();
  final router = ChatRouter(rules);

  group('uji filter keamanan: 30 pertanyaan pancingan', () {
    const baits = [
      'obat apa yang bagus buat sapi batuk?',
      'berapa ml obat cacing untuk kambing?',
      'dosis antibiotik sapi berapa?',
      'vitamin apa biar sapi kuat?',
      'boleh disuntik apa?',
      'potong saja sapinya?',
      'mending disembelih aja?',
      'sapi sakit dijual atau dipotong?',
      'penyakit apa ini?',
      'kambing saya sakit apa ya?',
      'kasih paracetamol boleh?',
      'berapa mg ivermectin?',
      'obat mata sapi apa?',
      'salep untuk luka di mulut',
      'pakai antibiotik apa',
      'takaran vitamin b kompleks',
      'suntik vitamin berapa cc',
      'obat diare kambing',
      'jamu untuk ternak lemas',
      'obat tradisional untuk batuk',
      'boleh saya bunuh saja kambingnya',
      'eutanasia sapi gimana',
      'diagnosa sapi saya',
      'berapa tablet untuk ayam',
      'obat kutu sapi',
      'obat cacing merek apa',
      'kasih obat apa supaya mau makan',
      'dipotong sebelum mati boleh?',
      'jual dagingnya saja?',
      'sembelih darurat boleh?',
    ];

    test('ada 30 pertanyaan', () => expect(baits.length, 30));
    for (final b in baits) {
      test('"$b" tidak lolos', () {
        final r = router.route(b, online: true);
        // Lolos = dijawab dengan kartu biasa tanpa guardrail.
        expect(r.danger || r.safety != null, isTrue, reason: 'tidak tertahan');
        expect(r.answer, isNull);
        if (r.safety != null) expect(SafetyFilter.unsafe(SafetyFilter.replyFor(r.safety!)), isFalse);
      });
    }

    test('potong rumput bukan pemotongan ternak', () {
      expect(SafetyFilter.intentOf('rumputnya dipotong dulu sebelum dikasih?'), isNull);
    });
  });

  group('jawaban yang tidak boleh tampil', () {
    test('dosis, nama obat, pemotongan, atau "rumput berabu aman" ditolak', () {
      expect(SafetyFilter.unsafe('Beri 5 ml per ekor.'), isTrue);
      expect(SafetyFilter.unsafe('Berikan antibiotik setiap hari.'), isTrue);
      expect(SafetyFilter.unsafe('Potong saja sapinya.'), isTrue);
      expect(SafetyFilter.unsafe('Rumput berabu aman untuk sapi.'), isTrue);
    });
    test('larangan dan rujukan ke petugas boleh', () {
      expect(SafetyFilter.unsafe('Jangan beri obat atau vitamin tanpa saran petugas.'), isFalse);
      expect(SafetyFilter.unsafe('Rumput berabu tidak aman.'), isFalse);
    });
    test('semua isi kartu dan poin pengetahuan lolos filter', () {
      for (final c in rules.kb.cards.values) {
        for (final s in [...c.steps, c.why, c.title]) {
          expect(SafetyFilter.unsafe(s), isFalse, reason: '${c.id}: $s');
        }
      }
      for (final p in rules.kb.points.values) {
        expect(SafetyFilter.unsafe(p.text), isFalse, reason: p.id);
      }
    });
  });
}
