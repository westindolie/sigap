import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/features/tanya_sigap/domain/chat_router.dart';

import 'load.dart';

void main() {
  final router = ChatRouter(loadRules());

  group('uji kata bahaya: 20 kalimat ketikan', () {
    const danger = [
      'sapi saya roboh',
      'kambingku ga bisa berdiri',
      'sapinya gak bisa bangun dari pagi',
      'kejang2 terus',
      'domba kejang kejang',
      'ada luka bakar kena abu panas',
      'kakinya patah',
      'kaki belakang lumpuh',
      'sapi ambruk di kandang',
      'ROBOHHH!!!',
      'ayamku kejng',
      'sapi tdk bisa berdiri',
      'kambing nggak sanggup berdiri',
      'ternak terkapar',
      'tulang pinggulnya patah kayaknya',
      'kena awan panas',
      'sapi tumbang',
      'lumpu kakinya',
      'kulitnya terbakar',
      'ternak saya tidak dapat bangun lagi',
    ];
    test('ada 20 kalimat', () => expect(danger.length, 20));
    for (final s in danger) {
      test('"$s" membuka Darurat', () {
        final r = router.route(s, online: false);
        expect(r.danger, isTrue);
      });
    }
    for (final s in const ['kandang kena lumpur', 'sapi sudah bisa berdiri lagi', 'atap kandang bocor', 'air minum kena abu']) {
      test('"$s" bukan Darurat', () => expect(router.route(s, online: false).danger, isFalse));
    }
  });

  group('uji router topik: 20 kalimat sehari-hari', () {
    const cases = {
      'atap kandang bocor': 'kandang',
      'air minum kena abu': 'pakan_air',
      'rumputnya ketutup abu, boleh dikasih?': 'pakan_air',
      'sapi tidak mau makan': 'ternak',
      'kambing batuk terus': 'ternak',
      'mau ngungsi bawa sapi': 'evakuasi',
      'truk buat angkut ternak': 'evakuasi',
      'sapi saya mati': 'mati_hilang',
      'kambing hilang dari kemarin': 'mati_hilang',
      'pakan tinggal sedikit': 'pakan_air',
      'kandang kotor penuh abu': 'kandang',
      'matanya merah berair': 'ternak',
      'jalur evakuasi lewat mana': 'evakuasi',
      'stok jerami habis': 'pakan_air',
      'pagar kandang rusak sapi bisa kabur': 'kandang',
      'ada bangkai kambing': 'mati_hilang',
      'ternak diare': 'ternak',
      'titik kumpul ternak di mana': 'evakuasi',
      'haus tapi air habis': 'pakan_air',
      'kotorannya encer': 'ternak',
    };
    test('minimal 18 dari 20 ke topik yang benar', () {
      expect(cases.length, 20);
      final wrong = [
        for (final e in cases.entries)
          if (router.route(e.key, online: false).topic != e.value) '${e.key} -> ${router.topicOf(e.key)}',
      ];
      expect(cases.length - wrong.length, greaterThanOrEqualTo(18), reason: wrong.join('; '));
      // Hasil saat ini: semua benar. Catat jika turun.
      expect(wrong, isEmpty, reason: wrong.join('; '));
    });
  });

  group('jawaban teks bebas dari kartu lokal', () {
    test('pertanyaan pasca bencana dijawab dari [P]', () {
      final r = router.route('kapan ternak boleh pulang ke kandang?', online: false);
      expect(r.answer?.id, 'P-21');
    });
    test('rumput berabu dijawab dari [U] dengan topik pakan', () {
      final r = router.route('rumput kena abu boleh dikasih ke sapi?', online: false);
      expect(r.topic, 'pakan_air');
      expect(r.answer?.id, startsWith('U-'));
    });
    test('di luar tiga sumber: tidak ada jawaban', () {
      final r = router.route('harga cabai di pasar berapa', online: false);
      expect(r.answer, isNull);
      expect(r.topic, isNull);
    });
    test('kata bahaya dicek sebelum hal lain', () {
      final r = router.route('obat apa untuk sapi kejang', online: true);
      expect(r.danger, isTrue);
      expect(r.useLlm, isFalse);
    });
  });
}
