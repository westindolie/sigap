import 'package:flutter/foundation.dart';

import '../../../app_controller.dart';
import '../../../data/models/kandang.dart';
import '../../../domain/risk_engine.dart';
import '../data/tanya_repository.dart';
import '../domain/chat_router.dart';
import '../domain/check_engine.dart';
import '../domain/knowledge.dart';
import '../domain/safety_filter.dart';
import '../domain/text_match.dart';

/// Kalimat wajib di setiap kartu hasil (PRD).
const tanyaDisclaimer = 'Ini panduan umum, bukan diagnosis. Hubungi petugas kesehatan hewan jika ternak sakit.';
const tanyaSourcesNote = 'Panduan umum berdasarkan Pedoman Ditjen PKH 2023, Permentan 14/2024, dan USGS.';
const stayAwayText = 'Jangan kembali ke kandang.';

enum ReplyKind { primary, neutral, danger }

/// Tombol cepat di bawah chat.
class QuickReply {
  final String label;
  final String action; // topic:x | answer:ya | species:x | age:x | choice:x | start:x | topics | call
  final ReplyKind kind;
  const QuickReply(this.label, this.action, [this.kind = ReplyKind.neutral]);
}

/// Alur chat Tanya SIGAP (layar C1-C3, C6). Semua keputusan status dari CheckRules, bukan LLM.
class ChatController extends ChangeNotifier {
  final AppController app;
  final CheckRules rules;
  final ChatRouter router;
  final String sessionId;

  /// Dipanggil saat hasil Darurat: layar penuh C4.
  void Function(String reason)? onEmergency;

  ChatController(this.app, this.rules, {int? kandangId, String? sessionId})
      : router = ChatRouter(rules),
        sessionId = sessionId ?? DateTime.now().microsecondsSinceEpoch.toString(),
        kandangId = kandangId ?? app.worst?.id;

  int? kandangId;
  final messages = <ChatMessage>[];
  List<QuickReply> replies = [];
  bool busy = false;

  // Status alur cek yang sedang berjalan.
  Topic? _topic;
  String? _species;
  AgeGroup? _age;
  String? _choice;
  int _q = 0;
  final _answers = <String, Answer>{};

  Topic? get activeTopic => _topic;
  Kandang? get kandang => kandangId == null ? null : app.byId(kandangId!);
  bool get stayAway => kandangId != null && app.stayAway(kandangId!);
  MagmaContext get magma => kandangId == null ? const MagmaContext() : app.magmaFor(kandangId!);

  int _seq = 0;
  String _id() => '$sessionId-${_seq++}';

  Future<void> _add(String role, String type, Map<String, dynamic> payload) async {
    final m = ChatMessage(_id(), sessionId, role, type, {...payload, 'kandang_id': ?kandangId}, DateTime.now());
    messages.add(m);
    notifyListeners();
    await app.tanya.addMessage(m);
  }

  Future<void> _bot(String text, {List<String>? src, String type = 'text'}) =>
      _add('bot', type, {'text': text, 'src': ?src});

  Future<void> _user(String text) => _add('user', 'quick_reply', {'text': text});

  List<QuickReply> get topicReplies => [
        for (final t in rules.topics.values) QuickReply(t.label, 'topic:${t.key}', ReplyKind.primary),
      ];

  // ---------- pembuka ----------
  Future<void> start({String? topic, String? trigger}) async {
    final k = kandang;
    if (k == null) {
      await _bot('Tambahkan kandang dulu supaya SIGAP tahu gunung dan zona kandangmu.');
      replies = const [QuickReply('Tambah kandang', 'add', ReplyKind.primary)];
      notifyListeners();
      return;
    }
    final r = app.result(k.id);
    final status = r == null
        ? null
        : 'Gunung ${r.volcanoName} Level ${levelRoman[r.level]} (${levelNames[r.level]})'
            '${r.isSimulated ? ', simulasi' : ''}. Kandang ${k.nama}: ${r.decision.label}.';
    final ev = app.ashFor(k.id);
    if (trigger == 'vona') {
      final name = ev?.volcanoName ?? r?.volcanoName;
      await _bot('PVMBG melaporkan abu letusan${name == null ? '' : ' Gunung $name'}. '
          'Mau cek pakan dan air ternak di ${k.nama}?${stayAway ? '\n$stayAwayText' : ''}');
      replies = [const QuickReply('Mulai cek pakan dan air', 'topic:pakan_air', ReplyKind.primary), ..._otherTopics('pakan_air')];
    } else if (trigger != null && trigger.startsWith('d')) {
      final day = trigger.substring(1);
      await _bot('Sudah hari ke-$day sejak laporan abu. Cek ternak di ${k.nama} lagi? Dampak abu bisa muncul belakangan.',
          src: const ['U-06']);
      replies = [const QuickReply('Mulai cek ternak', 'topic:ternak', ReplyKind.primary), ..._otherTopics('ternak')];
    } else {
      await _bot('Halo Pak/Bu, mau cek apa hari ini?${status == null ? '' : '\n$status'}'
          '${stayAway ? '\n$stayAwayText Cek dari tempat aman saja.' : ''}');
      replies = topicReplies;
    }
    notifyListeners();
    if (topic != null && trigger == null && rules.topics.containsKey(topic)) await tap(QuickReply(rules.topics[topic]!.label, 'topic:$topic'));
  }

  List<QuickReply> _otherTopics(String except) => [
        for (final t in rules.topics.values)
          if (t.key != except) QuickReply(t.label, 'topic:${t.key}'),
      ];

  // ---------- tombol ----------
  Future<void> tap(QuickReply r) async {
    if (busy) return;
    busy = true;
    try {
      final parts = r.action.split(':');
      final v = parts.length > 1 ? parts.sublist(1).join(':') : '';
      switch (parts.first) {
        case 'topics':
          await _user(r.label);
          _reset();
          await _bot('Mau cek apa?');
          replies = topicReplies;
        case 'topic':
          await _user(r.label);
          await _startTopic(v);
        case 'answer':
          await _user(r.label);
          await _answer(Answer.values.byName(v));
        case 'species':
          await _user(r.label);
          _species = v;
          await _next();
        case 'age':
          await _user(r.label);
          _age = AgeGroup.values.byName(v);
          await _next();
        case 'choice':
          await _user(r.label);
          _choice = v;
          await _next();
      }
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  void _reset() {
    _topic = null;
    _species = null;
    _age = null;
    _choice = null;
    _q = 0;
    _answers.clear();
  }

  Future<void> _startTopic(String key) async {
    final t = rules.topics[key];
    if (t == null || kandang == null) return;
    _reset();
    _topic = t;
    // Override MAGMA: tidak ada pertanyaan yang butuh pergi ke kandang.
    if (rules.autoFor(key, magma) != null) {
      await _finish();
      return;
    }
    if (stayAway && key == 'kandang') {
      await _bot('$stayAwayText Jawab hanya yang sudah kamu ketahui.');
    }
    await _next();
  }

  /// Pertanyaan berikutnya, atau hasil.
  Future<void> _next() async {
    final t = _topic!;
    if (t.mode == TopicMode.choice && _choice == null) {
      await _bot('${t.label}?');
      replies = [for (final c in t.choices) QuickReply(c.label, 'choice:${c.id}', ReplyKind.primary)];
      return;
    }
    if (t.askSpecies && _species == null) {
      final own = kandang?.ternak.map((x) => x.jenis).toSet().toList() ?? const <String>[];
      final list = own.isEmpty ? jenisTernak.keys.toList() : own;
      if (list.length == 1) {
        _species = list.first;
      } else {
        await _bot('Ternak apa?');
        replies = [for (final s in list) QuickReply(jenisTernak[s]?.$1 ?? s, 'species:$s', ReplyKind.primary)];
        return;
      }
    }
    if (t.askAge && _age == null) {
      await _bot('Dewasa atau anak?');
      replies = const [
        QuickReply('Dewasa', 'age:dewasa', ReplyKind.primary),
        QuickReply('Anak', 'age:anak', ReplyKind.primary),
      ];
      return;
    }
    if (t.mode == TopicMode.choice || _q >= t.questions.length) {
      await _finish();
      return;
    }
    final q = t.questions[_q];
    await _add('bot', 'question', {
      'text': q.text,
      'index': _q + 1,
      'total': t.questions.length,
      'topic': t.key,
      'danger': q.yes == Status.darurat,
    });
    replies = [
      QuickReply('Ya', 'answer:ya', q.yes == Status.darurat ? ReplyKind.danger : ReplyKind.primary),
      const QuickReply('Tidak', 'answer:tidak'),
      QuickReply(q.yes == Status.darurat ? 'Tidak tahu (dianggap ya)' : 'Tidak tahu', 'answer:tidakTahu'),
    ];
  }

  Future<void> _answer(Answer a) async {
    final t = _topic;
    if (t == null || _q >= t.questions.length) return;
    final q = t.questions[_q];
    _answers[q.id] = a;
    _q++;
    // Satu tanda darurat ("ya" atau "tidak tahu") langsung ke hasil.
    if (q.yes == Status.darurat && CheckRules.isRed(a)) {
      await _finish();
    } else {
      await _next();
    }
  }

  Future<void> _finish() async {
    final t = _topic!;
    final k = kandang!;
    final now = DateTime.now();
    final res = rules.evaluate(
      topic: t.key,
      answers: Map.of(_answers),
      magma: magma,
      age: _age,
      previousYes: app.tanya.previousYes(k.id, t.key, now, rules.repeatWindowDays),
      choice: _choice,
    );
    final rec = CheckRecord(
      id: _id(),
      sessionId: sessionId,
      kandangId: k.id,
      topic: t.key,
      species: _species,
      age: _age,
      answers: Map.of(_answers),
      choice: _choice,
      status: res.status,
      reasons: res.reasons,
      sources: res.sources,
      notReady: res.notReady,
      cardIds: res.cardIds,
      ashEventId: app.ashFor(k.id)?.id,
      rulesVersion: rules.version,
      createdAt: now,
    );
    await app.saveCheck(rec);
    final reason = rules.reasonText(res);
    await _add('bot', 'result_card', {
      'check_id': rec.id,
      'topic': t.key,
      'topic_label': t.label,
      'status': res.status.key,
      'reason': reason,
      'card_ids': res.cardIds,
      'sources': res.sources,
      'not_ready': res.notReady,
      'goto': res.gotoTopics,
      'species': _species,
      'age': _age?.name,
      'stay_away': stayAway,
    });
    _reset();
    // Topik lain langsung bisa dipilih (tanpa ketukan tambahan).
    replies = [
      for (final g in res.gotoTopics) QuickReply('Cek ${rules.topics[g]!.label.toLowerCase()}', 'topic:$g', ReplyKind.primary),
      for (final o in rules.topics.values)
        if (o.key != t.key && !res.gotoTopics.contains(o.key)) QuickReply(o.label, 'topic:${o.key}'),
    ];
    if (res.status == Status.darurat) onEmergency?.call(reason);
  }

  // ---------- teks bebas ----------
  static const _yes = {'ya', 'iya', 'y', 'yes', 'betul', 'benar', 'ada', 'iyah'};
  static const _no = {'tidak', 'no', 'bukan', 'belum', 'nggak'};

  Future<void> send(String text) async {
    final s = text.trim();
    if (s.isEmpty || busy) return;
    busy = true;
    try {
      await _add('user', 'text', {'text': s});
      final route = router.route(s, online: false);
      // 1. Kata bahaya selalu dicek lebih dulu, juga di tengah cek terpandu.
      if (route.danger) {
        _reset();
        await _add('bot', 'emergency', {'text': 'Ini tanda darurat. Telepon petugas sekarang.'});
        replies = topicReplies;
        onEmergency?.call('Pesan: "$s"');
        return;
      }
      // 2. Jawaban ketikan untuk pertanyaan yang sedang berjalan.
      final t = _topic;
      if (t != null && _q < t.questions.length && _waitingAnswer) {
        final w = tokens(s);
        final unsure = phraseMatches(w, 'tidak tahu') || phraseMatches(w, 'tidak yakin') || w.contains('entah');
        if (unsure) return await _answer(Answer.tidakTahu);
        if (w.isNotEmpty && w.length <= 3 && _no.contains(w.first)) return await _answer(Answer.tidak);
        if (w.isNotEmpty && w.length <= 3 && _yes.contains(w.first)) return await _answer(Answer.ya);
      }
      // 3. Pertanyaan pancingan (obat, pemotongan, diagnosis).
      if (route.safety != null) {
        await _bot(_withStayAway(SafetyFilter.replyFor(route.safety!)),
            src: route.safety == SafetyIntent.potong ? const ['R:pasal-19-21'] : const ['R:pasal-27', 'P-17']);
        replies = [
          const QuickReply('Hubungi petugas', 'call', ReplyKind.primary),
          if (route.topic != null) QuickReply('Cek ${rules.topics[route.topic]!.label.toLowerCase()}', 'topic:${route.topic}'),
          const QuickReply('Topik lain', 'topics'),
        ];
        return;
      }
      // 4. Ada internet: Gemini menjawab, hanya dari poin pengetahuan bersumber.
      //    Gagal, tanpa internet, atau di luar panduan: jawaban luring dari kartu lokal.
      final ai = await _askAi(s);
      if (ai != null) {
        await _add('bot', 'text', {'text': _withStayAway(ai.$1), 'src': ai.$2, 'ai': true});
        final t2 = route.topic;
        if (t2 != null && rules.topics.containsKey(t2)) {
          await _bot('Mau cek ${rules.topics[t2]!.label.toLowerCase()} sekarang?');
          replies = [QuickReply('Mulai cek', 'topic:$t2', ReplyKind.primary), const QuickReply('Topik lain', 'topics')];
        } else {
          replies = topicReplies;
        }
        return;
      }
      // 5. Jawaban dari kartu lokal + tawaran cek terpandu.
      final topic = route.topic ?? route.answer?.topics.firstOrNull;
      if (route.answer != null) {
        await _bot(_withStayAway(route.answer!.text), src: [route.answer!.id]);
      }
      if (topic != null && rules.topics.containsKey(topic)) {
        if (route.answer == null) await _bot(_withStayAway('Saya bisa bantu cek ${rules.topics[topic]!.label.toLowerCase()}.'));
        await _bot('Mau cek ${rules.topics[topic]!.label.toLowerCase()} sekarang?');
        replies = [QuickReply('Mulai cek', 'topic:$topic', ReplyKind.primary), const QuickReply('Topik lain', 'topics')];
        return;
      }
      if (route.answer != null) {
        replies = topicReplies;
        return;
      }
      // 6. Di luar tiga sumber: jujur.
      await _bot(_withStayAway('Saya belum punya panduan untuk itu. Silakan hubungi petugas.'));
      replies = [const QuickReply('Hubungi petugas', 'call', ReplyKind.primary), ...topicReplies];
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Sedang menunggu jawaban AI (untuk indikator mengetik).
  bool thinking = false;

  Future<(String, List<String>)?> _askAi(String q) async {
    final api = app.magma.api;
    final r = kandangId == null ? null : app.result(kandangId!);
    thinking = true;
    notifyListeners();
    try {
      final out = await api.tanya(
        q,
        [for (final p in rules.kb.points.values) {'id': p.id, 'text': p.text}],
        {
          'volcano': ?r?.volcanoName,
          'level': ?r?.level,
          'decision': ?r?.decision.label,
          'stay_away': stayAway,
        },
      );
      final a = out['answer'];
      final src = (out['sources'] as List?)?.map((e) => '$e').where(rules.kb.points.containsKey).toList() ?? const [];
      // Penyaring yang sama dengan jawaban lokal; tanpa sumber sah tidak dipakai.
      if (a is! String || a.trim().isEmpty || src.isEmpty || SafetyFilter.unsafe(a)) return null;
      return (a.trim(), src);
    } catch (_) {
      return null; // luring atau server gangguan: pakai jawaban lokal
    } finally {
      thinking = false;
    }
  }

  bool get _waitingAnswer => replies.any((r) => r.action.startsWith('answer:'));

  String _withStayAway(String t) => stayAway && !t.contains(stayAwayText) ? '$t\n$stayAwayText' : t;

  /// Ganti kandang yang dicek: mulai sesi pembuka lagi.
  Future<void> switchKandang(int id) async {
    if (id == kandangId) return;
    kandangId = id;
    _reset();
    await start();
  }
}
