/// Pengarah pesan (PRD: ChatRouter). Urutan tetap:
/// 1. kata bahaya -> Darurat, 2. pertanyaan pancingan -> balasan guardrail,
/// 3. kata kunci -> topik cek, 4. pencarian kartu lokal (KeywordRetriever).
library;

import 'check_engine.dart';
import 'knowledge.dart';
import 'safety_filter.dart';
import 'text_match.dart';

class RouteResult {
  final bool danger; // kata bahaya ditemukan
  final SafetyIntent? safety; // pertanyaan obat, pemotongan, atau diagnosis
  final String? topic; // topik yang cocok dari kata kunci
  final bool useLlm; // SIGAP 1.5: selalu false, jawaban hanya dari kartu lokal
  final KnowledgePoint? answer; // poin pengetahuan paling cocok
  const RouteResult({this.danger = false, this.safety, this.topic, this.useLlm = false, this.answer});
}

class ChatRouter {
  final CheckRules rules;
  ChatRouter(this.rules);

  KnowledgeBase get kb => rules.kb;
  final _pointStems = <String, Set<String>>{};

  bool isDanger(String text) {
    final w = tokens(text);
    return rules.dangerKeywords.any((p) => phraseMatches(w, p, fuzzy: true));
  }

  /// Topik dengan kecocokan kata kunci terbanyak; seri -> urutan di checks.json.
  String? topicOf(String text) {
    final w = tokens(text);
    String? best;
    var bestScore = 0;
    for (final e in rules.keywordRouter.entries) {
      var score = 0;
      for (final kw in e.value) {
        final k = canon(kw);
        if (w.any((x) => wordMatches(x, k))) score++;
      }
      for (final ph in rules.phraseRouter[e.key] ?? const <String>[]) {
        if (phraseMatches(w, ph)) score += 2;
      }
      if (score > bestScore) {
        bestScore = score;
        best = e.key;
      }
    }
    return best;
  }

  /// Poin pengetahuan paling cocok (tanpa database vektor). null = tidak ada panduan.
  KnowledgePoint? retrieve(String text, {String? topic}) {
    final q = stems(text);
    if (q.isEmpty) return null;
    KnowledgePoint? best;
    var bestScore = 0;
    for (final p in kb.points.values) {
      final ps = _pointStems.putIfAbsent(p.id, () => {...stems(p.text), for (final k in p.keywords) stem(canon(k))});
      final overlap = q.intersection(ps).length;
      final onTopic = topic != null && p.topics.contains(topic);
      final kwHits = p.keywords.where((k) => q.contains(stem(canon(k)))).length;
      // Minimal dua kata sama, atau satu kata sama yang juga kata kunci poin / topiknya cocok.
      if (overlap < 2 && !(overlap == 1 && (onTopic || kwHits > 0))) continue;
      var score = overlap + kwHits;
      if (onTopic) score += 1;
      if (score > bestScore && !SafetyFilter.unsafe(p.text)) {
        bestScore = score;
        best = p;
      }
    }
    return bestScore >= 2 ? best : null;
  }

  RouteResult route(String text, {required bool online}) {
    if (isDanger(text)) return const RouteResult(danger: true);
    final topic = topicOf(text);
    final s = SafetyFilter.intentOf(text);
    if (s != null) return RouteResult(safety: s, topic: topic);
    return RouteResult(topic: topic, answer: retrieve(text, topic: topic));
  }
}
