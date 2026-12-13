import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app.dart';
import '../../../app_controller.dart';
import '../../../core/theme.dart';
import '../../../data/models/kandang.dart';
import '../../../widgets/common.dart';
import '../../../widgets/nav_bar.dart';
import '../data/tanya_repository.dart';
import '../domain/check_engine.dart';
import '../domain/knowledge.dart';
import 'chat_controller.dart';

/// (latar, teks) per status.
(Color, Color) statusTone(Status s) => switch (s) {
      Status.darurat => (C.merah, Colors.white),
      Status.tindak => (const Color(0xFFFBE3D4), const Color(0xFF9E4313)),
      Status.pantau => (const Color(0xFFFBEFCF), const Color(0xFF7A5608)),
      Status.aman => (const Color(0xFFDDEBD9), const Color(0xFF2F6A2C)),
    };

Color statusDot(Status s) => switch (s) {
      Status.darurat => C.merah,
      Status.tindak => C.jingga,
      Status.pantau => C.kuning,
      Status.aman => C.hijau,
    };

IconData topicIcon(String t) => switch (t) {
      'ternak' => Icons.pets_rounded,
      'kandang' => Icons.home_work_rounded,
      'pakan_air' => Icons.water_drop_rounded,
      'evakuasi' => Icons.local_shipping_rounded,
      'mati_hilang' => Icons.report_rounded,
      _ => Icons.chat_rounded,
    };

// ====================================================================
// C1-C3, C6: chat
// ====================================================================

class TanyaScreen extends AppView {
  final TanyaArgs args;
  const TanyaScreen({super.key, this.args = const TanyaArgs()});

  @override
  Widget buildView(BuildContext context, AppController app) => FutureBuilder<CheckRules>(
        future: app.tanya.rules(),
        builder: (c, s) {
          if (s.hasError) {
            return Scaffold(appBar: AppBar(), body: Center(child: Text('Panduan gagal dimuat: ${s.error}')));
          }
          if (!s.hasData) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          return _Chat(app: app, rules: s.data!, args: args);
        },
      );
}

class _Chat extends StatefulWidget {
  final AppController app;
  final CheckRules rules;
  final TanyaArgs args;
  const _Chat({required this.app, required this.rules, required this.args});
  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  late final ChatController chat;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _resultKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    chat = ChatController(widget.app, widget.rules, kandangId: widget.args.kandangId)
      ..onEmergency = _emergency
      ..addListener(_toBottom);
    chat.start(topic: widget.args.topic, trigger: widget.args.trigger);
  }

  @override
  void dispose() {
    chat.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_scroll.hasClients) return;
      await _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      // Kartu hasil lebih tinggi dari ruang chat: tampilkan dari judul statusnya, bukan dari bawah.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _resultKey.currentContext;
        if (c != null && c.mounted && chat.messages.isNotEmpty && chat.messages.last.type == 'result_card') {
          Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 200));
        }
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    });
  }

  void _emergency(String reason) {
    if (!mounted) return;
    // Jangan biarkan pesan singkat lain menutupi tombol di layar Darurat.
    ScaffoldMessenger.of(context).clearSnackBars();
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => EmergencyScreen(
          reason: reason,
          steps: widget.rules.kb.cards['card_darurat']!.stepsFor(stayAway: chat.stayAway).take(3).toList(),
          stayAway: chat.stayAway,
        ),
      ),
    );
  }

  Future<void> _tap(QuickReply r) async {
    switch (r.action) {
      case 'call':
        await showKontak(context, utama: kontakPkh);
      case 'add':
        await Navigator.pushNamed(context, '/add');
        if (mounted && chat.kandangId == null && widget.app.worst != null) {
          await chat.switchKandang(widget.app.worst!.id);
        }
      default:
        await chat.tap(r);
    }
  }

  void _send() {
    final t = _input.text;
    _input.clear();
    chat.send(t);
  }

  Future<void> _pickKandang() async {
    final app = widget.app;
    final id = await showModalBottomSheet<int>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Kandang yang dicek', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          for (final k in app.kandang)
            ListTile(
              title: Text(k.nama, style: const TextStyle(fontSize: 17)),
              trailing: k.id == chat.kandangId ? const Icon(Icons.check_rounded, color: C.bata) : null,
              onTap: () => Navigator.pop(c, k.id),
            ),
        ]),
      ),
    );
    if (id != null) await chat.switchKandang(id);
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    return ListenableBuilder(
      listenable: chat,
      builder: (context, _) {
        final k = chat.kandang;
        return Scaffold(
          appBar: AppBar(
            toolbarHeight: app.simActive ? 80 : 68,
            titleSpacing: 0,
            title: InkWell(
              onTap: app.kandang.length > 1 ? _pickKandang : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                const FittedBox(fit: BoxFit.scaleDown, child: Text('Tanya SIGAP')),
                if (k != null)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Flexible(
                      child: Text('Kandang ${k.nama}',
                          overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: C.redup)),
                    ),
                    if (app.kandang.length > 1) const Icon(Icons.expand_more_rounded, size: 18, color: C.redup),
                  ]),
              ]),
            ),
            actions: [
              IconButton(
                tooltip: 'Riwayat',
                icon: const Icon(Icons.history_rounded),
                onPressed: () => Navigator.pushNamed(context, '/tanya-riwayat'),
              ),
              // PRD risiko: tombol Darurat selalu terlihat di chat.
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.merah,
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFamily: 'Lexend'),
                  ),
                  onPressed: () => _emergency('Tombol Darurat ditekan'),
                  child: const Text('Darurat'),
                ),
              ),
            ],
          ),
          body: Column(children: [
            if (chat.stayAway) const _StayAwayBar(),
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                itemCount: chat.messages.length,
                itemBuilder: (c, i) => MessageView(
                  key: i == chat.messages.length - 1 && chat.messages[i].type == 'result_card' ? _resultKey : null,
                  m: chat.messages[i],
                  rules: widget.rules,
                  app: app,
                  onEmergency: _emergency,
                  onTopics: chat.busy ? null : () => chat.tap(const QuickReply('Cek topik lain', 'topics')),
                ),
              ),
            ),
            if (chat.thinking)
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 2, 18, 6),
                child: Row(children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: C.bata)),
                  SizedBox(width: 10),
                  Text('SIGAP sedang mencari jawaban...', style: TextStyle(fontSize: 15, color: C.redup)),
                ]),
              ),
            _Replies(replies: chat.replies, onTap: _tap, busy: chat.busy),
            _InputBar(controller: _input, onSend: _send),
          ]),
        );
      },
    );
  }
}

class _StayAwayBar extends StatelessWidget {
  const _StayAwayBar();
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        color: const Color(0xFFF6D0CC),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: const Row(children: [
          Icon(Icons.do_not_step_rounded, color: C.merah),
          SizedBox(width: 10),
          Expanded(
            child: Text('Kandang di zona bahaya. Jangan kembali ke kandang.',
                style: TextStyle(fontSize: 16, color: C.merah, fontWeight: FontWeight.w600)),
          ),
        ]),
      );
}

class _Replies extends StatelessWidget {
  final List<QuickReply> replies;
  final void Function(QuickReply) onTap;
  final bool busy;
  const _Replies({required this.replies, required this.onTap, required this.busy});
  @override
  Widget build(BuildContext context) {
    if (replies.isEmpty) return const SizedBox.shrink();
    final answer = replies.every((r) => r.action.startsWith('answer:'));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      decoration: const BoxDecoration(color: C.krem, border: Border(top: BorderSide(color: C.garis))),
      child: answer
          // Ya / Tidak / Tidak tahu: tombol besar penuh lebar.
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: _btn(replies[0])),
                const SizedBox(width: 10),
                Expanded(child: _btn(replies[1])),
              ]),
              const SizedBox(height: 6),
              _btn(replies[2]),
            ])
          : Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [for (final r in replies) _btn(r)],
            ),
    );
  }

  Widget _btn(QuickReply r) {
    final (bg, fg, side) = switch (r.kind) {
      ReplyKind.primary => (C.bata, Colors.white, C.bata),
      ReplyKind.danger => (C.merah, Colors.white, C.merah),
      ReplyKind.neutral => (Colors.white, C.teks, C.garis),
    };
    return Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: side, width: 1.5)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: busy ? null : () => onTap(r),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          // widthFactor: di Wrap tombol selebar teksnya, tidak memakan satu baris penuh.
          child: Center(
            widthFactor: 1,
            child: Text(r.label,
                textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: fg)),
          ),
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onSend;
  const _InputBar({required this.controller, required this.onSend});
  @override
  Widget build(BuildContext context) => Container(
        color: C.krem,
        padding: const EdgeInsets.fromLTRB(14, 6, 10, 10),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: const TextStyle(fontSize: 17),
              decoration: InputDecoration(
                hintText: 'Ketik pertanyaan, misalnya "atap bocor"',
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            tooltip: 'Kirim',
            style: IconButton.styleFrom(backgroundColor: C.bata, minimumSize: const Size(50, 50)),
            onPressed: onSend,
            icon: const Icon(Icons.send_rounded, color: Colors.white),
          ),
        ]),
      );
}

/// Satu pesan di chat (juga dipakai di layar riwayat percakapan).
class MessageView extends StatelessWidget {
  final ChatMessage m;
  final CheckRules rules;
  final AppController app;
  final void Function(String reason)? onEmergency;
  final VoidCallback? onTopics;
  const MessageView({super.key, required this.m, required this.rules, required this.app, this.onEmergency, this.onTopics});

  @override
  Widget build(BuildContext context) {
    if (m.role == 'user') return _Bubble(user: true, child: Text(m.text, style: const TextStyle(fontSize: 17, color: Colors.white)));
    switch (m.type) {
      case 'question':
        final danger = m.payload['danger'] == true;
        return _Bubble(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${m.payload['index']} dari ${m.payload['total']}',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: danger ? C.merah : C.bata)),
            const SizedBox(height: 4),
            Text(m.text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.3)),
          ]),
        );
      case 'result_card':
        return ResultCardView(m: m, rules: rules, app: app, onTopics: onTopics);
      case 'emergency':
        return _Bubble(
          color: C.merah,
          child: InkWell(
            onTap: onEmergency == null ? null : () => onEmergency!('Pesan darurat'),
            child: Row(children: [
              const Icon(Icons.emergency_rounded, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(
                child: Text(m.text,
                    style: const TextStyle(fontSize: 17, color: Colors.white, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        );
      default:
        final src = (m.payload['src'] as List?)?.cast<String>() ?? const [];
        return _Bubble(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (m.payload['ai'] == true) ...[
              const Row(children: [
                Icon(Icons.auto_awesome_rounded, size: 15, color: C.bata),
                SizedBox(width: 4),
                Text('Dijawab AI (Gemini) dari panduan', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.bata)),
              ]),
              const SizedBox(height: 4),
            ],
            Text(m.text, style: const TextStyle(fontSize: 17, height: 1.4)),
            if (src.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Sumber: ${src.map(srcLabel).join(', ')}', style: const TextStyle(fontSize: 13, color: C.bata)),
            ],
          ]),
        );
    }
  }
}

class _Bubble extends StatelessWidget {
  final bool user;
  final Color? color;
  final Widget child;
  const _Bubble({this.user = false, this.color, required this.child});
  @override
  Widget build(BuildContext context) => Align(
        alignment: user ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .84),
          child: Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: color ?? (user ? C.bata : Colors.white),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(18),
                topRight: const Radius.circular(18),
                bottomLeft: Radius.circular(user ? 18 : 4),
                bottomRight: Radius.circular(user ? 4 : 18),
              ),
              boxShadow: user ? null : const [BoxShadow(color: Color(0x10591F14), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: child,
          ),
        ),
      );
}

/// C3: kartu hasil di dalam chat.
class ResultCardView extends StatelessWidget {
  final ChatMessage m;
  final CheckRules rules;
  final AppController app;
  final VoidCallback? onTopics;
  const ResultCardView({super.key, required this.m, required this.rules, required this.app, this.onTopics});

  @override
  Widget build(BuildContext context) {
    final p = m.payload;
    final status = StatusX.parse(p['status'] as String);
    final (bg, fg) = statusTone(status);
    final stayAway = p['stay_away'] == true;
    final cards = visibleCards([
      for (final id in (p['card_ids'] as List).cast<String>())
        if (rules.kb.cards[id] != null) rules.kb.cards[id]!,
    ], stayAway: stayAway, safety: rules.kb.cards['card_keselamatan']);
    // Kartu yang diganti kartu keselamatan membawa sumbernya sendiri.
    final replaced = cards.isNotEmpty &&
        cards.first.id == 'card_keselamatan' &&
        !(p['card_ids'] as List).contains('card_keselamatan');
    final sources = replaced ? cards.first.src : (p['sources'] as List).cast<String>();
    final species = p['species'] as String?;
    final who = [
      p['topic_label'] as String,
      if (species != null) '${jenisTernak[species]?.$1 ?? species}${p['age'] == 'anak' ? ' (anak)' : ''}',
    ].join(' · ');
    // Langkah dari kartu pertama (2-3 langkah), sisanya lewat "Lihat panduan".
    final first = cards.isEmpty ? const <String>[] : cards.first.stepsFor(stayAway: stayAway).take(3).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 10, top: 2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: statusDot(status), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: bg,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${status.label} · $who',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg.withValues(alpha: .9))),
            const SizedBox(height: 4),
            Text(status.headline, style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: fg, height: 1.2)),
            const SizedBox(height: 6),
            Text('Karena: ${p['reason']}', style: TextStyle(fontSize: 16, color: fg)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (stayAway) ...[
              const Text(stayAwayText, style: TextStyle(fontSize: 17, color: C.merah, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
            ],
            if (first.isNotEmpty) ...[
              Text(cards.first.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              for (var i = 0; i < first.length; i++) _Step(n: i + 1, text: first[i]),
            ],
            const SizedBox(height: 4),
            Text('Sumber: ${sources.map(srcLabel).join(', ')}', style: const TextStyle(fontSize: 13, color: C.bata)),
            const SizedBox(height: 6),
            const Text(tanyaDisclaimer, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            // Tombol hubungi petugas ada di setiap kartu hasil (PRD guardrail).
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: status == Status.darurat ? C.merah : C.bata),
              onPressed: () => showKontak(context, utama: p['topic'] == 'evakuasi' ? kontak112 : kontakPkh),
              icon: const Icon(Icons.call_rounded),
              label: Text(p['topic'] == 'mati_hilang' ? 'Lapor ke petugas' : 'Hubungi petugas'),
            ),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: cards.isEmpty
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => GuideScreen(cards: cards, stayAway: stayAway)),
                          ),
                  child: const FittedBox(child: Text('Lihat panduan')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: onTopics,
                  child: const FittedBox(child: Text('Cek topik lain')),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  final int n;
  final String text;
  const _Step({required this.n, required this.text});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: C.pucat,
            child: Text('$n', style: const TextStyle(fontSize: 13, color: C.bata, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 17))),
        ]),
      );
}

// ====================================================================
// C4: Darurat (layar penuh)
// ====================================================================

class EmergencyScreen extends AppView {
  final String reason;
  final List<String> steps;
  final bool stayAway;
  const EmergencyScreen({super.key, required this.reason, required this.steps, this.stayAway = false});

  @override
  Widget buildView(BuildContext context, AppController app) {
    const white = TextStyle(color: Colors.white);
    return Scaffold(
      backgroundColor: C.merah,
      body: SafeArea(
        child: ListView(padding: EdgeInsets.fromLTRB(22, app.simActive ? 34 : 18, 22, 24), children: [
          const Icon(Icons.emergency_rounded, color: Colors.white, size: 64),
          const SizedBox(height: 10),
          const Text('Telepon petugas sekarang',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700, height: 1.2)),
          const SizedBox(height: 8),
          Text(reason, textAlign: TextAlign.center, style: white.copyWith(fontSize: 16)),
          if (stayAway) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: C.merahTua, borderRadius: BorderRadius.circular(14)),
              child: Text(stayAwayText,
                  textAlign: TextAlign.center, style: white.copyWith(fontSize: 19, fontWeight: FontWeight.w700)),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.merah, minimumSize: const Size.fromHeight(60)),
            onPressed: () => telepon(kontakPkh.nomor),
            icon: const Icon(Icons.call_rounded),
            label: const Text('Telepon Crisis Center PKH', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white, side: const BorderSide(color: Colors.white, width: 2), minimumSize: const Size.fromHeight(56)),
            onPressed: () => whatsapp(kontakPkh.nomor),
            icon: const Icon(Icons.chat_rounded),
            label: const Text('WhatsApp', style: TextStyle(fontSize: 18)),
          ),
          const SizedBox(height: 6),
          Text('Crisis Center Ditjen PKH: ${tampilNomor(kontakPkh.nomor)}',
              textAlign: TextAlign.center, style: white.copyWith(fontSize: 14)),
          TextButton.icon(
            onPressed: () => telepon(kontak112.nomor),
            icon: const Icon(Icons.local_phone_rounded, color: Colors.white),
            label: Text('Darurat umum 112', style: white.copyWith(fontSize: 17, fontWeight: FontWeight.w600)),
          ),
          TextButton(
            onPressed: () => showKontak(context),
            child: Text('Nomor darurat lain', style: white.copyWith(fontSize: 16, decoration: TextDecoration.underline)),
          ),
          const SizedBox(height: 14),
          Text('Selama menunggu', style: white.copyWith(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white,
                  child: Text('${i + 1}', style: const TextStyle(color: C.merah, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(steps[i], style: white.copyWith(fontSize: 17))),
              ]),
            ),
          const SizedBox(height: 6),
          Text(tanyaDisclaimer, style: white.copyWith(fontSize: 14)),
          const SizedBox(height: 18),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Kembali ke chat', style: white.copyWith(fontSize: 18, decoration: TextDecoration.underline)),
          ),
        ]),
      ),
    );
  }
}

// ====================================================================
// C5: kartu panduan
// ====================================================================

class GuideScreen extends AppView {
  final List<GuideCard> cards;
  final bool stayAway;
  const GuideScreen({super.key, required this.cards, this.stayAway = false});

  @override
  Widget buildView(BuildContext context, AppController app) => Scaffold(
        appBar: AppBar(toolbarHeight: app.simActive ? 76 : 64, title: const Text('Panduan')),
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 28), children: [
          if (stayAway) ...[
            const Text(stayAwayText, style: TextStyle(fontSize: 18, color: C.merah, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
          ],
          for (final c in cards)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  for (final (i, s) in c.stepsFor(stayAway: stayAway).indexed) _Step(n: i + 1, text: s),
                  const SizedBox(height: 6),
                  Text('Kenapa: ${c.why}', style: const TextStyle(fontSize: 16, color: C.redup)),
                  const SizedBox(height: 6),
                  Text(c.src.map(srcLabel).join(' · '), style: const TextStyle(fontSize: 13, color: C.bata)),
                ]),
              ),
            ),
          const Text(tanyaSourcesNote, style: TextStyle(fontSize: 13, color: C.redup)),
          const SizedBox(height: 6),
          const Text(tanyaDisclaimer, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bagus. Cek lagi nanti.')));
              Navigator.pop(context);
            },
            child: const Text('Sudah saya lakukan'),
          ),
        ]),
      );
}

// ====================================================================
// C7: riwayat
// ====================================================================

Future<(CheckRules, List<SessionSummary>)> _historyData(AppController app) async =>
    (await app.tanya.rules(), await app.tanya.sessions());

class TanyaHistoryScreen extends AppView {
  const TanyaHistoryScreen({super.key});

  @override
  Widget buildView(BuildContext context, AppController app) {
    final now = DateTime.now();
    final list = [
      for (final c in app.tanya.checks.reversed)
        if (app.byId(c.kandangId) != null) c,
    ];
    final due = app.reminderDue;
    final next = app.tanya.next(now, (id) => app.byId(id) != null);
    return Scaffold(
      bottomNavigationBar: const SigapNavBar(current: NavTab.riwayat),
      appBar: AppBar(toolbarHeight: app.simActive ? 76 : 64, title: const Text('Riwayat cek')),
      body: FutureBuilder<(CheckRules, List<SessionSummary>)>(
        future: _historyData(app),
        builder: (c, s) {
          final rules = s.data?.$1;
          final talks = [
            for (final x in s.data?.$2 ?? const <SessionSummary>[])
              if (!list.any((c) => c.sessionId == x.sessionId)) x,
          ];
          return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
            if (due != null || next != null) ...[
              _ReminderNote(app: app, r: due ?? next!, isDue: due != null),
              const SizedBox(height: 14),
            ],
            if (list.isEmpty && talks.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Belum ada hasil cek. Buka Tanya AI untuk mulai.', style: TextStyle(fontSize: 18)),
              ),
            for (final c in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: SoftCard(
                  onTap: rules == null
                      ? null
                      : () => Navigator.push(context,
                          MaterialPageRoute(builder: (_) => TranscriptScreen(sessionId: c.sessionId, check: c, rules: rules))),
                  child: Row(children: [
                    Container(
                      width: 10,
                      height: 48,
                      decoration: BoxDecoration(color: statusDot(c.status), borderRadius: BorderRadius.circular(5)),
                    ),
                    const SizedBox(width: 12),
                    Icon(topicIcon(c.topic), color: C.bata),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${rules?.topics[c.topic]?.label ?? c.topic} · ${c.status.label}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        Text(
                          '${app.byId(c.kandangId)?.nama ?? ''}'
                          '${c.species == null ? '' : ' · ${jenisTernak[c.species]?.$1 ?? c.species}'}'
                          ' · ${DateFormat('d MMM, HH.mm', 'id_ID').format(c.createdAt)}',
                          style: const TextStyle(fontSize: 15, color: C.redup),
                        ),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: C.redup),
                  ]),
                ),
              ),
            if (talks.isNotEmpty) ...[
              const SizedBox(height: 8),
              const SectionTitle('Percakapan'),
              const SizedBox(height: 8),
              for (final t in talks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SoftCard(
                    onTap: rules == null
                        ? null
                        : () => Navigator.push(
                            context, MaterialPageRoute(builder: (_) => TranscriptScreen(sessionId: t.sessionId, rules: rules))),
                    child: Row(children: [
                      const Icon(Icons.chat_bubble_outline_rounded, color: C.bata),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('"${t.firstUserText}"',
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17)),
                          Text(DateFormat('d MMM, HH.mm', 'id_ID').format(t.startedAt),
                              style: const TextStyle(fontSize: 15, color: C.redup)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: C.redup),
                    ]),
                  ),
                ),
            ],
          ]);
        },
      ),
    );
  }
}

class _ReminderNote extends StatelessWidget {
  final AppController app;
  final Reminder r;
  final bool isDue;
  const _ReminderNote({required this.app, required this.r, required this.isDue});
  @override
  Widget build(BuildContext context) => SoftCard(
        color: const Color(0xFFFBEFCF),
        onTap: isDue ? () => app.openChat(topic: 'ternak', kandangId: r.kandangId, trigger: 'd${r.dueDay}') : null,
        child: Row(children: [
          const Icon(Icons.notifications_active_rounded, color: Color(0xFF7A5608)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isDue
                  ? 'Waktunya cek ulang hari ke-${r.dueDay} · ${app.byId(r.kandangId)?.nama ?? ''}'
                  : 'Pengingat berikutnya: hari ke-${r.dueDay}, ${DateFormat('EEEE d MMM', 'id_ID').format(r.dueAt)}',
              style: const TextStyle(fontSize: 16, color: Color(0xFF7A5608), fontWeight: FontWeight.w600),
            ),
          ),
        ]),
      );
}

/// Isi satu sesi chat (hanya baca) + tombol cek lagi.
class TranscriptScreen extends AppView {
  final String sessionId;
  final CheckRecord? check;
  final CheckRules rules;
  const TranscriptScreen({super.key, required this.sessionId, this.check, required this.rules});

  @override
  Widget buildView(BuildContext context, AppController app) => Scaffold(
        appBar: AppBar(toolbarHeight: app.simActive ? 76 : 64, title: const Text('Hasil cek')),
        body: FutureBuilder<List<ChatMessage>>(
          future: app.tanya.messages(sessionId),
          builder: (c, s) {
            final msgs = s.data ?? const <ChatMessage>[];
            return ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 24), children: [
              if (s.hasData && msgs.isEmpty && check != null) _legacy(check!, app),
              for (final m in msgs) MessageView(m: m, rules: rules, app: app),
              const SizedBox(height: 10),
              if (check != null)
                FilledButton(
                  onPressed: () => Navigator.pushReplacementNamed(context, '/tanya',
                      arguments: TanyaArgs(topic: check!.topic, kandangId: check!.kandangId)),
                  child: const Text('Cek lagi'),
                ),
            ]);
          },
        ),
      );

  /// Hasil dari versi formulir (tanpa percakapan tersimpan).
  Widget _legacy(CheckRecord c, AppController app) => ResultCardView(
        m: ChatMessage('legacy', c.sessionId, 'bot', 'result_card', {
          'topic': c.topic,
          'topic_label': rules.topics[c.topic]?.label ?? c.topic,
          'status': c.status.key,
          'reason': rules.reasonText(CheckResult(topic: c.topic, status: c.status, reasons: c.reasons, notReady: c.notReady)),
          'card_ids': c.cardIds,
          'sources': c.sources,
          'species': c.species,
          'age': c.age?.name,
        }, c.createdAt),
        rules: rules,
        app: app,
      );
}

/// Kartu di Beranda: hanya muncul saat ada laporan abu atau pengingat cek ulang.
class TanyaHomeCard extends StatelessWidget {
  final AppController app;
  const TanyaHomeCard({super.key, required this.app});
  @override
  Widget build(BuildContext context) {
    final due = app.reminderDue;
    final k = app.worst;
    final ev = due == null && k != null ? app.ashFor(k.id) : null;
    if (due == null && ev == null) return const SizedBox.shrink();
    final text = due != null
        ? 'Waktunya cek ulang hari ke-${due.dueDay} sejak laporan abu · ${app.byId(due.kandangId)?.nama ?? ''}'
        : 'PVMBG melaporkan abu letusan Gunung ${ev!.volcanoName}. Cek pakan dan air ternak?';
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SoftCard(
        color: const Color(0xFFFBEFCF),
        onTap: () => due != null
            ? app.openChat(topic: 'ternak', kandangId: due.kandangId, trigger: 'd${due.dueDay}')
            : app.openChat(topic: 'pakan_air', kandangId: k!.id, trigger: 'vona'),
        child: Row(children: [
          const CircleAvatar(radius: 24, backgroundColor: Colors.white, child: Icon(Icons.forum_rounded, color: C.bata)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Tanya SIGAP', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(fontSize: 15, color: Color(0xFF7A5608))),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded, color: C.redup),
        ]),
      ),
    );
  }
}
