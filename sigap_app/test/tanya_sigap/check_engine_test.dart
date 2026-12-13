import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/features/tanya_sigap/domain/check_engine.dart';
import 'package:sigap_app/features/tanya_sigap/domain/knowledge.dart';

import 'load.dart';

void main() {
  final rules = loadRules();

  Map<String, Answer> all(String topic, Answer a) => {for (final q in rules.topics[topic]!.questions) q.id: a};

  group('25 kasus tertulis, 5 per topik', () {
    final cases = (jsonDecode(File('test/tanya_sigap/cases.json').readAsStringSync()) as List).cast<Map<String, dynamic>>();
    test('ada 25 kasus, 5 per topik', () {
      expect(cases.length, 25);
      for (final t in rules.topics.keys) {
        expect(cases.where((c) => c['topic'] == t).length, 5, reason: t);
      }
    });
    for (final c in cases) {
      test('${c['topic']}: ${c['name']}', () {
        final topic = c['topic'] as String;
        final answers = <String, Answer>{
          ...all(topic, c['yes_all'] == true ? Answer.ya : Answer.tidak),
          for (final id in (c['yes'] as List? ?? const [])) id as String: Answer.ya,
          for (final id in (c['no'] as List? ?? const [])) id as String: Answer.tidak,
          for (final id in (c['unknown'] as List? ?? const [])) id as String: Answer.tidakTahu,
        };
        final r = rules.evaluate(
          topic: topic,
          answers: answers,
          magma: MagmaContext(level: c['level'] as int? ?? 1, inZone: c['in_zone'] == true),
          age: c['age'] == null ? AgeGroup.dewasa : AgeGroup.values.byName(c['age'] as String),
          previousYes: {...(c['previous'] as List? ?? const []).cast<String>()},
          choice: c['choice'] as String?,
        );
        expect(r.status.key, c['expect'], reason: c['src'] as String);
        expect(r.cardIds, isNotEmpty);
        expect(r.sources, isNotEmpty);
        if (c['not_ready'] != null) expect(r.notReady, c['not_ready']);
        if (c['goto'] != null) expect(r.gotoTopics, c['goto']);
        expect(rules.reasonText(r), isNotEmpty);
      });
    }
  });

  group('aturan umum', () {
    const calm = MagmaContext(level: 1);

    test('status akhir = status tertinggi', () {
      final r = rules.evaluate(
        topic: 'pakan_air',
        answers: {...all('pakan_air', Answer.tidak), 'p_tempat_terbuka': Answer.ya, 'p_rumput_abu': Answer.ya},
        magma: calm,
      );
      expect(r.status, Status.tindak);
      expect(r.cardIds, containsAll(['card_rumput_abu', 'card_pakan_tertutup']));
    });

    test('3 jawaban Pantau dalam satu topik -> Tindak hari ini', () {
      final r = rules.evaluate(
        topic: 'ternak',
        answers: {
          ...all('ternak', Answer.tidak),
          't_stres_panas': Answer.ya,
          't_iritasi': Answer.ya,
          't_batuk': Answer.ya,
        },
        magma: calm,
      );
      expect(r.status, Status.tindak);
      expect(r.reasons, contains('aturan:pantau_3'));
    });

    test('2 jawaban Pantau tetap Pantau', () {
      final r = rules.evaluate(
        topic: 'ternak',
        answers: {...all('ternak', Answer.tidak), 't_stres_panas': Answer.ya, 't_iritasi': Answer.ya},
        magma: calm,
      );
      expect(r.status, Status.pantau);
    });

    test('"Tidak tahu" pada pertanyaan Darurat dihitung "Ya"', () {
      for (final q in rules.topics['ternak']!.questions.where((q) => q.yes == Status.darurat)) {
        final r = rules.evaluate(topic: 'ternak', answers: {q.id: Answer.tidakTahu}, magma: calm);
        expect(r.status, Status.darurat, reason: q.id);
        expect(r.cardIds, contains('card_darurat'));
      }
    });

    test('ternak muda naik satu tingkat', () {
      final adult = rules.evaluate(topic: 'ternak', answers: {'t_tidak_makan': Answer.ya}, magma: calm);
      final young =
          rules.evaluate(topic: 'ternak', answers: {'t_tidak_makan': Answer.ya}, magma: calm, age: AgeGroup.anak);
      expect(adult.status, Status.tindak);
      expect(young.status, Status.darurat);
      expect(young.sources, contains('U-10'));
    });

    test('ternak muda hanya berlaku untuk topik Ternak', () {
      final r = rules.evaluate(topic: 'kandang', answers: all('kandang', Answer.tidak), magma: calm, age: AgeGroup.anak);
      expect(r.status, Status.aman);
    });

    test('masalah yang sama muncul lagi naik satu tingkat', () {
      final r = rules.evaluate(
          topic: 'kandang', answers: {'k_kotor': Answer.ya}, magma: calm, previousYes: {'k_kotor'});
      expect(r.status, Status.tindak);
      expect(r.reasons, contains('aturan:berulang'));
    });

    test('override MAGMA hanya saat Awas DAN di zona bahaya', () {
      for (final (lv, zone, expectDarurat) in [(4, true, true), (4, false, false), (3, true, false), (2, true, false)]) {
        final r = rules.evaluate(
            topic: 'kandang', answers: all('kandang', Answer.tidak), magma: MagmaContext(level: lv, inZone: zone));
        expect(r.status == Status.darurat, expectDarurat, reason: 'level $lv zona $zone');
        if (expectDarurat) expect(r.cardIds, contains('card_keselamatan'));
      }
    });

    test('evakuasi: Siaga dengan persiapan belum lengkap -> Tindak hari ini', () {
      final r = rules.evaluate(
        topic: 'evakuasi',
        answers: {...all('evakuasi', Answer.ya), 'e_surat': Answer.tidakTahu},
        magma: const MagmaContext(level: 3),
      );
      expect(r.status, Status.tindak);
      expect(r.notReady, ['surat kepemilikan ternak']);
      expect(r.cardIds, ['card_persiapan_evakuasi']);
    });

    test('hasil dengan aturan yang sama selalu sama (offline, deterministik)', () {
      final a = {...all('pakan_air', Answer.tidak), 'p_air_abu': Answer.ya};
      final r1 = rules.evaluate(topic: 'pakan_air', answers: a, magma: calm);
      final r2 = rules.evaluate(topic: 'pakan_air', answers: a, magma: calm);
      expect(r1.status, r2.status);
      expect(r1.cardIds, r2.cardIds);
      expect(r1.sources, r2.sources);
    });

    test('kartu hasil maksimal 3 dan selalu punya sumber', () {
      final r = rules.evaluate(topic: 'pakan_air', answers: all('pakan_air', Answer.ya), magma: calm);
      expect(r.cardIds.length, lessThanOrEqualTo(3));
      expect(r.sources, isNotEmpty);
    });
  });

  group('jejak sumber', () {
    final kb = rules.kb;
    test('setiap pertanyaan, aturan, dan pilihan punya sumber yang sah', () {
      for (final t in rules.topics.values) {
        for (final q in t.questions) {
          expect(q.src, isNotEmpty, reason: q.id);
          expect(q.src.every(kb.validSrc), isTrue, reason: q.id);
        }
        for (final a in t.autos) {
          expect(a.src.every(kb.validSrc), isTrue, reason: a.id);
        }
        for (final c in t.choices) {
          expect(c.src.every(kb.validSrc), isTrue, reason: c.id);
        }
      }
    });

    test('setiap kartu punya 3-5 langkah, alasan, dan sumber yang sah', () {
      expect(kb.cards.length, greaterThanOrEqualTo(10));
      for (final c in kb.cards.values) {
        expect(c.steps.length, inInclusiveRange(3, 5), reason: c.id);
        expect(c.why, isNotEmpty);
        expect(c.src.every(kb.validSrc), isTrue, reason: c.id);
      }
    });

    test('item tanpa sumber ditolak saat dimuat', () {
      final bad = jsonDecode(File('assets/ai/cards.json').readAsStringSync()) as Map<String, dynamic>;
      (bad['cards'] as List).add({'id': 'x', 'title': 'x', 'steps': ['a', 'b', 'c'], 'why': 'x', 'src': []});
      expect(() => KnowledgeBase.fromJson(bad), throwsFormatException);
      final bad2 = jsonDecode(File('assets/ai/cards.json').readAsStringSync()) as Map<String, dynamic>;
      (bad2['cards'] as List).add({'id': 'y', 'title': 'y', 'steps': ['a', 'b', 'c'], 'why': 'y', 'src': ['U-99']});
      expect(() => KnowledgeBase.fromJson(bad2), throwsFormatException);
    });

    test('poin khusus petugas (angka fluor) tidak ada di aplikasi', () {
      expect(kb.points.containsKey('U-11'), isFalse);
      for (final p in kb.points.values) {
        expect(p.text.contains('µg'), isFalse, reason: p.id);
      }
    });

    test('label sumber terbaca', () {
      expect(srcLabel('P:SOP-penampungan-4e'), '[P] SOP penampungan 4e');
      expect(srcLabel('R:pasal-15-17'), '[R] Pasal 15-17');
      expect(srcLabel('U-07'), '[U-07]');
    });
  });

  test('zona bahaya: kartu pekerjaan di kandang diganti kartu keselamatan', () {
    final kb = loadKb();
    final safety = kb.cards['card_keselamatan']!;
    final work = [kb.cards['card_perbaiki_naungan']!, kb.cards['card_air_bersih']!];
    expect(visibleCards(work, stayAway: false, safety: safety), work);
    final v = visibleCards(work, stayAway: true, safety: safety);
    expect(v.map((c) => c.id), ['card_keselamatan', 'card_air_bersih']);
    expect(v.first.stepsFor(stayAway: true).length, 3);
  });
}
