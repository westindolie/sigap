/// Mesin cek Tanya SIGAP (PRD: CheckEngine). Status hanya dari aturan ini:
/// offline, hasil sama setiap kali, LLM tidak pernah menentukan status.
library;

import 'knowledge.dart';

enum TopicMode { questions, checklist, choice }

class CheckQuestion {
  final String id;
  final String text;
  final String short;
  final Status? yes; // null untuk topik daftar cek (evakuasi)
  final List<String> src;
  final String? card;
  final String? goto;
  const CheckQuestion(this.id, this.text, this.short, this.yes, this.src, this.card, this.goto);
}

/// Aturan otomatis dari data MAGMA. Satu-satunya bentuk: "in_zone && level == 4".
class AutoRule {
  final String id;
  final String short;
  final Status status;
  final List<String> src;
  final String card;
  const AutoRule(this.id, this.short, this.status, this.src, this.card);
  bool applies(MagmaContext m) => m.inZone && m.level == 4;
}

class Choice {
  final String id;
  final String label;
  final String short;
  final Status status;
  final List<String> src;
  final String card;
  const Choice(this.id, this.label, this.short, this.status, this.src, this.card);
}

class Topic {
  final String key;
  final String label;
  final TopicMode mode;
  final bool askSpecies;
  final bool askAge;
  final List<CheckQuestion> questions;
  final List<AutoRule> autos;
  final List<Choice> choices;
  final Map<String, List<String>> cards;
  const Topic(this.key, this.label, this.mode, this.askSpecies, this.askAge, this.questions, this.autos, this.choices,
      this.cards);

  CheckQuestion? question(String id) {
    for (final q in questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  Choice? choice(String id) {
    for (final c in choices) {
      if (c.id == id) return c;
    }
    return null;
  }
}

/// Konteks dari MAGMA untuk kandang yang dicek.
class MagmaContext {
  final int level; // 1-4
  final bool inZone; // kandang di dalam radius atau zona gunung api
  const MagmaContext({this.level = 1, this.inZone = false});
}

class CheckResult {
  final String topic;
  final Status status;
  final List<String> reasons;
  final List<String> sources;
  final List<String> cardIds;
  final List<String> notReady; // khusus evakuasi
  final List<String> gotoTopics;
  const CheckResult({
    required this.topic,
    required this.status,
    this.reasons = const [],
    this.sources = const [],
    this.cardIds = const [],
    this.notReady = const [],
    this.gotoTopics = const [],
  });
}

class CheckRules {
  final String version;
  final List<String> dangerKeywords;
  final Map<String, List<String>> keywordRouter;
  final Map<String, List<String>> phraseRouter;
  final Map<String, Topic> topics; // urutan sesuai JSON
  final int pantauToTindak;
  final int repeatWindowDays;
  final List<int> followupDays;
  final KnowledgeBase kb;

  CheckRules._(this.version, this.dangerKeywords, this.keywordRouter, this.phraseRouter, this.topics,
      this.pantauToTindak, this.repeatWindowDays, this.followupDays, this.kb);

  factory CheckRules.fromJson(Map<String, dynamic> m, KnowledgeBase kb) {
    String card(String owner, Object? id) {
      if (id is! String || !kb.cards.containsKey(id)) throw FormatException('Kartu tidak ada di "$owner": $id');
      return id;
    }

    final topics = <String, Topic>{};
    for (final e in (m['topics'] as Map<String, dynamic>).entries) {
      final t = e.value as Map<String, dynamic>;
      final mode = switch (t['mode'] as String?) {
        'checklist' => TopicMode.checklist,
        'choice' => TopicMode.choice,
        _ => TopicMode.questions,
      };
      final qs = [
        for (final q in (t['questions'] as List? ?? const []).cast<Map<String, dynamic>>())
          CheckQuestion(
            q['id'] as String,
            q['text'] as String,
            q['short'] as String,
            mode == TopicMode.questions ? StatusX.parse(q['yes'] as String) : null,
            kb.checkSrc(q['id'] as String, q['src']),
            q['card'] == null ? null : card(q['id'] as String, q['card']),
            q['goto'] as String?,
          ),
      ];
      final autos = [
        for (final a in (t['auto'] as List? ?? const []).cast<Map<String, dynamic>>())
          if (a['when'] == 'in_zone && level == 4')
            AutoRule(a['id'] as String, a['short'] as String, StatusX.parse(a['status'] as String),
                kb.checkSrc(a['id'] as String, a['src']), card(a['id'] as String, a['card']))
          else
            throw FormatException('Aturan otomatis tidak dikenal: ${a['when']}'),
      ];
      final choices = [
        for (final c in (t['choices'] as List? ?? const []).cast<Map<String, dynamic>>())
          Choice(c['id'] as String, c['label'] as String, c['short'] as String, StatusX.parse(c['status'] as String),
              kb.checkSrc(c['id'] as String, c['src']), card(c['id'] as String, c['card'])),
      ];
      final cards = {
        for (final c in (t['cards'] as Map<String, dynamic>? ?? const {}).entries)
          c.key: [for (final id in (c.value as List).cast<String>()) card('${e.key}.${c.key}', id)],
      };
      topics[e.key] = Topic(e.key, t['label'] as String, mode, t['ask_species'] == true, t['ask_age'] == true, qs,
          autos, choices, cards);
    }
    for (final t in topics.values) {
      for (final q in t.questions) {
        if (q.goto != null && !topics.containsKey(q.goto)) throw FormatException('Topik tujuan tidak ada: ${q.goto}');
      }
    }
    final r = m['rules'] as Map<String, dynamic>;
    Map<String, List<String>> lists(Object? x) => {
          for (final e in (x as Map<String, dynamic>? ?? const {}).entries) e.key: (e.value as List).cast<String>(),
        };
    return CheckRules._(
      m['version'] as String,
      (m['danger_keywords'] as List).cast<String>(),
      lists(m['keyword_router']),
      lists(m['phrase_router']),
      topics,
      r['pantau_to_tindak'] as int,
      r['repeat_window_days'] as int,
      (r['followup_days'] as List).cast<int>(),
      kb,
    );
  }

  /// "Tidak tahu" pada pertanyaan Darurat dihitung "Ya" (aturan kehati-hatian).
  static bool isRed(Answer? a) => a == Answer.ya || a == Answer.tidakTahu;

  /// Auto-aturan MAGMA yang berlaku untuk topik ini (mis. Awas + zona bahaya).
  AutoRule? autoFor(String topic, MagmaContext magma) {
    for (final a in topics[topic]?.autos ?? const <AutoRule>[]) {
      if (a.applies(magma)) return a;
    }
    return null;
  }

  CheckResult evaluate({
    required String topic,
    required Map<String, Answer> answers,
    required MagmaContext magma,
    AgeGroup? age,
    Set<String> previousYes = const {},
    String? choice,
  }) {
    final t = topics[topic] ?? (throw ArgumentError('Topik tidak dikenal: $topic'));

    // Override MAGMA: status Awas dan kandang di zona bahaya.
    final auto = autoFor(topic, magma);
    if (auto != null) {
      final ids = {auto.card, ...?t.cards['darurat']}.toList();
      return _done(t, auto.status, [auto.id], {...auto.src}, ids);
    }

    switch (t.mode) {
      case TopicMode.choice:
        final c = t.choice(choice ?? '') ?? (throw ArgumentError('Pilihan tidak dikenal: $choice'));
        return _done(t, c.status, [c.id], {...c.src}, [c.card]);

      case TopicMode.checklist:
        final notReady = [
          for (final q in t.questions)
            if (answers.containsKey(q.id) && answers[q.id] != Answer.ya) q,
        ];
        if (notReady.isEmpty) {
          return _done(t, Status.aman, ['siap_semua'], {}, t.cards['aman'] ?? const []);
        }
        var status = Status.pantau;
        final reasons = [for (final q in notReady) q.id];
        if (magma.level >= 3) {
          status = Status.tindak;
          reasons.add('aturan:siaga_belum_siap');
        }
        return _done(t, status, reasons, {for (final q in notReady) ...q.src}, t.cards['belum_siap'] ?? const [],
            notReady: [for (final q in notReady) q.short],
            gotoTopics: [for (final q in notReady) ?q.goto]);

      case TopicMode.questions:
        final reasons = <String>[];
        final sources = <String>{};
        final cardIds = <String>[];

        // Langkah 1: tanda darurat.
        final red = t.questions.where((q) => q.yes == Status.darurat && isRed(answers[q.id])).toList();
        if (red.isNotEmpty) {
          for (final q in red) {
            reasons.add(answers[q.id] == Answer.tidakTahu ? '${q.id}:tidak_tahu' : q.id);
            sources.addAll(q.src);
          }
          return _done(t, Status.darurat, reasons, sources, {...?t.cards['darurat'], for (final q in red) ?q.card}.toList());
        }

        // Langkah 2: tanda lain. "Tidak tahu" = Pantau (belum yakin, cek ulang).
        var status = Status.aman;
        var pantauYes = 0;
        for (final q in t.questions) {
          final a = answers[q.id];
          if (a == null || a == Answer.tidak || q.yes == Status.darurat) continue;
          final s = a == Answer.ya ? q.yes! : Status.pantau;
          if (a == Answer.ya && q.yes == Status.pantau) pantauYes++;
          reasons.add(a == Answer.ya ? q.id : '${q.id}:tidak_tahu');
          sources.addAll(q.src);
          if (q.card != null) cardIds.add(q.card!);
          if (s.index > status.index) status = s;
        }
        if (pantauYes >= pantauToTindak && status.index < Status.tindak.index) {
          status = Status.tindak;
          reasons.add('aturan:pantau_$pantauToTindak');
        }
        if (reasons.isEmpty) reasons.add('tanpa_masalah');
        // Ternak muda lebih rentan [U-10].
        if (t.askAge && age == AgeGroup.anak) {
          status = status.up();
          reasons.add('aturan:ternak_muda');
          sources.add('U-10');
        }
        // Masalah yang sama muncul lagi: dampak abu bisa muncul belakangan [U-06].
        final yes = {for (final e in answers.entries) if (e.value == Answer.ya) e.key};
        if (yes.intersection(previousYes).isNotEmpty) {
          status = status.up();
          reasons.add('aturan:berulang');
          sources.add('U-06');
        }
        final ids = cardIds.isEmpty ? (t.cards['aman'] ?? const <String>[]) : cardIds.toSet().take(3).toList();
        return _done(t, status, reasons, sources, ids);
    }
  }

  CheckResult _done(Topic t, Status s, List<String> reasons, Set<String> sources, List<String> cardIds,
          {List<String> notReady = const [], List<String> gotoTopics = const []}) =>
      CheckResult(
        topic: t.key,
        status: s,
        reasons: reasons,
        sources: {...sources, for (final id in cardIds) ...?kb.cards[id]?.src}.toList(),
        cardIds: cardIds,
        notReady: notReady,
        gotoTopics: gotoTopics,
      );

  /// Kalimat alasan singkat untuk kartu hasil.
  String reasonText(CheckResult r) {
    final t = topics[r.topic];
    final parts = <String>[];
    for (final id in r.reasons) {
      final base = id.split(':').first;
      final q = t?.question(base);
      final short = q?.short ??
          t?.choice(base)?.short ??
          [for (final a in t?.autos ?? const <AutoRule>[]) if (a.id == base) a.short].firstOrNull;
      if (t?.mode == TopicMode.checklist && q != null) continue; // dirangkum di bawah
      if (short != null) {
        parts.add(id.endsWith(':tidak_tahu') ? 'belum yakin: $short' : short);
      } else if (id.startsWith('aturan:pantau_')) {
        parts.add('$pantauToTindak tanda atau lebih');
      } else if (id == 'aturan:ternak_muda') {
        parts.add('ternak muda');
      } else if (id == 'aturan:berulang') {
        parts.add('masalah yang sama muncul lagi');
      } else if (id == 'aturan:siaga_belum_siap') {
        parts.add('status gunung Siaga atau Awas');
      } else if (id == 'tanpa_masalah') {
        parts.add('tidak ada masalah ditemukan');
      } else if (id == 'siap_semua') {
        parts.add('semua persiapan sudah ada');
      }
    }
    if (r.notReady.isNotEmpty) parts.insert(0, 'belum siap: ${r.notReady.join(', ')}');
    return parts.join(' + ');
  }
}
