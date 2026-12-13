import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../../../core/db.dart';
import '../domain/check_engine.dart';
import '../domain/knowledge.dart';

/// Satu pesan chat (tabel chat_messages).
class ChatMessage {
  final String id;
  final String sessionId;
  final String role; // user | bot
  final String type; // text | quick_reply | question | result_card | card | emergency
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  const ChatMessage(this.id, this.sessionId, this.role, this.type, this.payload, this.createdAt);

  String get text => payload['text'] as String? ?? '';

  Map<String, Object?> toRow() => {
        'id': id,
        'session_id': sessionId,
        'role': role,
        'type': type,
        'payload_json': jsonEncode(payload),
        'created_at': createdAt.toIso8601String(),
      };

  factory ChatMessage.fromRow(Map<String, Object?> r) => ChatMessage(
        r['id'] as String,
        r['session_id'] as String,
        r['role'] as String,
        r['type'] as String,
        jsonDecode(r['payload_json'] as String) as Map<String, dynamic>,
        DateTime.parse(r['created_at'] as String),
      );
}

/// Satu hasil cek (tabel checks).
class CheckRecord {
  final String id;
  final String sessionId;
  final int kandangId;
  final String topic;
  final String? species;
  final AgeGroup? age;
  final Map<String, Answer> answers;
  final String? choice;
  final Status status;
  final List<String> reasons;
  final List<String> sources;
  final List<String> notReady;
  final List<String> cardIds;
  final String? ashEventId;
  final String rulesVersion;
  final DateTime createdAt;

  const CheckRecord({
    required this.id,
    required this.sessionId,
    required this.kandangId,
    required this.topic,
    this.species,
    this.age,
    required this.answers,
    this.choice,
    required this.status,
    required this.reasons,
    required this.sources,
    this.notReady = const [],
    required this.cardIds,
    this.ashEventId,
    required this.rulesVersion,
    required this.createdAt,
  });

  Set<String> get yes => {for (final e in answers.entries) if (e.value == Answer.ya) e.key};

  Map<String, Object?> toRow() => {
        'id': id,
        'session_id': sessionId,
        'kandang_id': kandangId,
        'topic': topic,
        'species': species,
        'age_group': age?.name,
        'answers_json': jsonEncode({
          for (final e in answers.entries) e.key: e.value.name,
          if (choice != null) '_choice': choice,
        }),
        'status': status.key,
        'reasons_json': jsonEncode({'reasons': reasons, 'sources': sources, 'not_ready': notReady}),
        'card_ids_json': jsonEncode(cardIds),
        'ash_event_id': ashEventId,
        'rules_version': rulesVersion,
        'created_at': createdAt.toIso8601String(),
      };

  factory CheckRecord.fromRow(Map<String, Object?> r) {
    final a = jsonDecode(r['answers_json'] as String) as Map<String, dynamic>;
    final why = jsonDecode(r['reasons_json'] as String) as Map<String, dynamic>;
    return CheckRecord(
      id: r['id'] as String,
      sessionId: r['session_id'] as String,
      kandangId: r['kandang_id'] as int,
      topic: r['topic'] as String,
      species: r['species'] as String?,
      age: r['age_group'] == null ? null : AgeGroup.values.byName(r['age_group'] as String),
      answers: {
        for (final e in a.entries)
          if (!e.key.startsWith('_')) e.key: Answer.values.byName(e.value as String),
      },
      choice: a['_choice'] as String?,
      status: StatusX.parse(r['status'] as String),
      reasons: (why['reasons'] as List).cast<String>(),
      sources: (why['sources'] as List).cast<String>(),
      notReady: (why['not_ready'] as List? ?? const []).cast<String>(),
      cardIds: (jsonDecode(r['card_ids_json'] as String) as List).cast<String>(),
      ashEventId: r['ash_event_id'] as String?,
      rulesVersion: r['rules_version'] as String,
      createdAt: DateTime.parse(r['created_at'] as String),
    );
  }
}

/// Pengingat cek ulang hari ke-1, 3, 7, 10, 14, 21 setelah laporan abu (tabel followup_reminders).
class Reminder {
  final int id;
  final int kandangId;
  final String ashEventId;
  final int dueDay;
  final DateTime dueAt;
  final bool done;
  const Reminder(this.id, this.kandangId, this.ashEventId, this.dueDay, this.dueAt, this.done);

  factory Reminder.fromRow(Map<String, Object?> r) => Reminder(
        r['id'] as int,
        r['kandang_id'] as int,
        r['ash_event_id'] as String,
        r['due_day'] as int,
        DateTime.parse(r['due_at'] as String),
        r['done'] == 1,
      );

  /// "SMR:2026-12-13" -> "SMR"
  String get volcanoCode => ashEventId.split(':').first;
}

/// Ringkasan satu sesi chat untuk layar Riwayat.
class SessionSummary {
  final String sessionId;
  final DateTime startedAt;
  final int? kandangId;
  final String firstUserText;
  const SessionSummary(this.sessionId, this.startedAt, this.kandangId, this.firstUserText);
}

/// Data Tanya SIGAP di HP: aturan dari aset, riwayat di sqflite. Tanpa server.
class TanyaRepository {
  final LocalStore store;
  TanyaRepository(this.store);

  static const maxMessages = 1500;

  CheckRules? _rules;
  List<CheckRecord> checks = []; // terlama di depan
  List<Reminder> reminders = [];

  Future<CheckRules> rules() async {
    final r = _rules;
    if (r != null) return r;
    final kb = KnowledgeBase.fromJson(
        jsonDecode(await rootBundle.loadString('assets/ai/cards.json')) as Map<String, dynamic>);
    return _rules = CheckRules.fromJson(
        jsonDecode(await rootBundle.loadString('assets/ai/checks.json')) as Map<String, dynamic>, kb);
  }

  Future<void> load() async {
    try {
      checks = [for (final r in await store.rows('checks', orderBy: 'created_at')) CheckRecord.fromRow(r)];
      reminders = [for (final r in await store.rows('followup_reminders', orderBy: 'due_at')) Reminder.fromRow(r)];
    } catch (_) {
      checks = [];
      reminders = [];
    }
    await _migrateOldHistory();
  }

  // ---------- pesan ----------
  Future<void> addMessage(ChatMessage m) => store.insertRow('chat_messages', m.toRow());

  Future<List<ChatMessage>> messages(String sessionId) async => [
        for (final r in await store.rows('chat_messages', where: 'session_id = ?', args: [sessionId], orderBy: 'created_at'))
          ChatMessage.fromRow(r),
      ];

  /// Sesi chat yang berisi pesan dari peternak, terbaru di atas.
  Future<List<SessionSummary>> sessions() async {
    final all = [for (final r in await store.rows('chat_messages', orderBy: 'created_at')) ChatMessage.fromRow(r)];
    if (all.length > maxMessages) {
      // Pangkas pesan lama supaya database tidak membengkak.
      final cut = all[all.length - maxMessages].createdAt.toIso8601String();
      for (final m in all.where((m) => m.createdAt.toIso8601String().compareTo(cut) < 0)) {
        await store.deleteRows('chat_messages', where: 'id = ?', args: [m.id]);
      }
    }
    final by = <String, List<ChatMessage>>{};
    for (final m in all) {
      by.putIfAbsent(m.sessionId, () => []).add(m);
    }
    final out = <SessionSummary>[];
    for (final e in by.entries) {
      final user = e.value.where((m) => m.role == 'user').toList();
      if (user.isEmpty) continue;
      final k = e.value.map((m) => m.payload['kandang_id']).whereType<int>().firstOrNull;
      out.add(SessionSummary(e.key, e.value.first.createdAt, k, user.first.text));
    }
    out.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return out;
  }

  // ---------- hasil cek ----------
  Future<void> addCheck(CheckRecord c) async {
    await store.insertRow('checks', c.toRow());
    checks = [...checks, c];
  }

  /// Jawaban "ya" pada cek sebelumnya (kandang dan topik sama, dalam jendela hari).
  Set<String> previousYes(int kandangId, String topic, DateTime now, int windowDays) => {
        for (final c in checks)
          if (c.kandangId == kandangId && c.topic == topic && now.difference(c.createdAt).inDays <= windowDays) ...c.yes,
      };

  Future<void> removeKandang(int kandangId) async {
    await store.deleteRows('checks', where: 'kandang_id = ?', args: [kandangId]);
    await store.deleteRows('followup_reminders', where: 'kandang_id = ?', args: [kandangId]);
    checks = checks.where((c) => c.kandangId != kandangId).toList();
    reminders = reminders.where((r) => r.kandangId != kandangId).toList();
  }

  // ---------- pengingat ----------
  /// Buat pengingat hari ke-N setelah [ashDate] yang belum lewat. Mengembalikan yang baru dibuat.
  Future<List<Reminder>> addFollowups(int kandangId, String ashEventId, DateTime ashDate, List<int> days,
      {required DateTime now}) async {
    final base = DateTime(ashDate.year, ashDate.month, ashDate.day, 8); // pukul 08.00
    final created = <Reminder>[];
    for (final d in days) {
      final due = base.add(Duration(days: d));
      if (!due.isAfter(now)) continue;
      if (reminders.any((r) => r.kandangId == kandangId && r.ashEventId == ashEventId && r.dueDay == d)) continue;
      await store.insertRow('followup_reminders', {
        'kandang_id': kandangId,
        'ash_event_id': ashEventId,
        'due_day': d,
        'due_at': due.toIso8601String(),
        'done': 0,
      });
    }
    final fresh = [for (final r in await store.rows('followup_reminders', orderBy: 'due_at')) Reminder.fromRow(r)];
    for (final r in fresh) {
      if (!reminders.any((x) => x.id == r.id)) created.add(r);
    }
    reminders = fresh;
    return created;
  }

  /// Cek yang dilakukan menutup pengingat yang sudah jatuh tempo untuk kandang itu.
  Future<List<Reminder>> closeDue(int kandangId, DateTime now) async {
    final closed = [
      for (final r in reminders)
        if (r.kandangId == kandangId && !r.done && !r.dueAt.isAfter(now)) r,
    ];
    for (final r in closed) {
      await store.updateRows('followup_reminders', {'done': 1}, where: 'id = ?', args: [r.id]);
    }
    if (closed.isNotEmpty) {
      reminders = [for (final r in await store.rows('followup_reminders', orderBy: 'due_at')) Reminder.fromRow(r)];
    }
    return closed;
  }

  /// Pengingat terlama yang sudah jatuh tempo dan belum dikerjakan.
  Reminder? due(DateTime now, bool Function(int kandangId) exists) {
    for (final r in reminders) {
      if (!r.done && !r.dueAt.isAfter(now) && exists(r.kandangId)) return r;
    }
    return null;
  }

  /// Pengingat berikutnya yang belum jatuh tempo.
  Reminder? next(DateTime now, bool Function(int kandangId) exists) {
    for (final r in reminders) {
      if (!r.done && r.dueAt.isAfter(now) && exists(r.kandangId)) return r;
    }
    return null;
  }

  // ---------- migrasi riwayat versi 1.2-1.4 (formulir) ----------
  static const _oldIds = {
    'rf_roboh': 't_roboh',
    'rf_kejang': 't_kejang',
    'rf_luka_bakar': 't_luka_bakar',
    'rf_patah': 't_patah',
    's_tidak_makan': 't_tidak_makan',
    's_lesu': 't_tidak_makan',
    's_kotoran_berair': 't_tidak_makan',
    's_mulut': 't_mulut',
    's_stres_panas': 't_stres_panas',
    's_iritasi': 't_iritasi',
    's_batuk': 't_batuk',
  };
  static const _oldLevel = {'darurat': 'darurat', 'cek_hari_ini': 'tindak', 'pantau': 'pantau', 'pencegahan': 'aman'};

  Future<void> _migrateOldHistory() async {
    final raw = await store.getSetting('health:history');
    if (raw == null) return;
    try {
      final r = await rules();
      for (final m in (jsonDecode(raw) as List).cast<Map<String, dynamic>>()) {
        final life = m['status'] as String? ?? 'hidup';
        final answers = <String, Answer>{};
        for (final e in (m['answers'] as Map<String, dynamic>? ?? const {}).entries) {
          final id = _oldIds[e.key];
          final a = Answer.values.asNameMap()[e.value];
          if (id != null && a != null && (answers[id] == null || a == Answer.ya)) answers[id] = a;
        }
        final topic = life == 'hidup' ? 'ternak' : 'mati_hilang';
        final age = m['age_group'] == 'anak' ? AgeGroup.anak : AgeGroup.dewasa;
        final res = r.evaluate(
            topic: topic, answers: answers, magma: const MagmaContext(), age: age, choice: life == 'hidup' ? null : life);
        final status = life == 'hidup' ? StatusX.parse(_oldLevel[m['level']] ?? res.status.key) : res.status;
        final c = CheckRecord(
          id: 'v1-${m['id']}',
          sessionId: 'v1-${m['id']}',
          kandangId: m['kandang_id'] as int,
          topic: topic,
          species: m['species'] as String?,
          age: age,
          answers: answers,
          choice: life == 'hidup' ? null : life,
          status: status,
          reasons: res.reasons,
          sources: res.sources,
          cardIds: res.cardIds,
          rulesVersion: '${m['rules_version'] ?? '0.3'} (formulir)',
          createdAt: DateTime.parse(m['created_at'] as String),
        );
        try {
          await store.insertRow('checks', c.toRow());
        } catch (_) {/* kandang sudah dihapus: lewati */}
      }
      checks = [for (final r in await store.rows('checks', orderBy: 'created_at')) CheckRecord.fromRow(r)];
    } catch (_) {/* riwayat lama rusak: diabaikan */}
    await store.setSetting('health:history', null);
  }
}
