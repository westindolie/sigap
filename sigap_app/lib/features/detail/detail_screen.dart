import 'package:flutter/material.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../data/magma_repository.dart';
import '../../domain/checklist.dart';
import '../../domain/risk_engine.dart';
import '../../data/models/geo_extras.dart';
import '../../data/models/kandang_status.dart';
import '../../widgets/common.dart';
import '../../widgets/geo_cards.dart';

/// Panduan hujan abu (PRD P1): langkah pakan dan air minum ternak. Konten statis.
const ashSteps = [
  'Tutup tempat pakan dan air minum ternak',
  'Simpan pakan di tempat tertutup atau ditutup terpal',
  'Jangan lepas ternak ke rumput yang tertutup abu',
  'Ganti air minum yang sudah tercampur abu dengan air bersih',
  'Masukkan ternak ke kandang beratap selama abu turun',
];

class DetailScreen extends AppView {
  final int kandangId;
  const DetailScreen({super.key, required this.kandangId});

  Future<void> _delete(BuildContext context, AppController app) async {
    final k = app.byId(kandangId);
    if (k == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus kandang?'),
        content: Text('${k.nama} dan catatan checklist-nya akan dihapus dari HP ini.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: C.merah, minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await app.deleteKandang(kandangId);
      if (context.mounted) Navigator.pop(context);
    }
  }

  @override
  Widget buildView(BuildContext context, AppController app) {
    final k = app.byId(kandangId);
    if (k == null) return const Scaffold(body: Center(child: Text('Kandang tidak ditemukan')));
    final r = app.result(kandangId);
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: app.simActive ? 76 : 64,
        title: Column(children: [
          Text(k.nama),
          if (r != null)
            Text('${r.volcanoName} · ${fmtKm(r.distanceKm)} km', style: const TextStyle(fontSize: 14, color: C.redup)),
        ]),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => _delete(context, app),
            itemBuilder: (_) => const [PopupMenuItem(value: 'hapus', child: Text('Hapus kandang'))],
          ),
        ],
      ),
      body: r == null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                const Text('Belum ada data status. Sambungkan internet lalu muat ulang.',
                    style: TextStyle(fontSize: 18)),
                const SizedBox(height: 16),
                FilledButton(onPressed: app.refresh, child: const Text('Muat ulang')),
              ]),
            )
          : _Body(app: app, r: r),
      bottomNavigationBar: r == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                child: FilledButton(
                  onPressed: () => Navigator.pushNamed(context, '/map', arguments: kandangId),
                  child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Lihat penampungan terdekat')),
                ),
              ),
            ),
    );
  }
}

class _Body extends StatefulWidget {
  final AppController app;
  final RiskResult r;
  const _Body({required this.app, required this.r});
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  bool _expand = false;
  Future<AshInfo?>? _ash;
  Future<(QuakeInfo?, List<QuakeInfo>)>? _quake;
  Future<List<WeatherWarning>>? _warn;
  Future<WeeklyNote?>? _weekly;

  @override
  void initState() {
    super.initState();
    final m = widget.app.magma;
    _ash = m.recentAsh(widget.r.volcanoCode);
    _weekly = m.weekly(widget.r.volcanoName);
    final k = widget.app.byId(widget.r.kandangId);
    if (k != null) {
      _quake = Future.wait([m.latestQuake(k.lat, k.lng), m.nearQuakes(k.lat, k.lng)])
          .then((x) => (x[0] as QuakeInfo?, x[1] as List<QuakeInfo>));
      _warn = m.warnings(k.lat, k.lng);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app, r = widget.r;
    final (bg, fg, ic) = decisionColors(r.decision);
    final cl = checklistLevelFor(r.decision);
    final items = checklist[cl] ?? const [];
    final done = app.checks(r.kandangId);
    final n = [for (var i = 0; i < items.length; i++) done.contains('$cl.$i')].where((e) => e).length;
    final where = r.inRadius == true
        ? 'Kandang di dalam radius bahaya${r.radiusKm == null ? '' : ' (${fmtKm(r.radiusKm!)} km)'}.'
        : r.inZone == true
            ? 'Kandang di daerah rawan gunung api.'
            : r.radiusKm != null
                ? 'Kandang di luar radius bahaya (${fmtKm(r.radiusKm!)} km).'
                : 'Radius bahaya belum diumumkan.';
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: ic,
                child: Icon(decisionIcon(r.decision), size: 30, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Keputusan: ${r.decision.label}',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg, letterSpacing: .3)),
                  const SizedBox(height: 2),
                  Text(decisionHeadline(r.decision),
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: fg, height: 1.2)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Text(decisionReason(r.decision), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            _Fact(Icons.landscape_rounded,
                '${r.volcanoName}${r.isSimulated ? ' (simulasi)' : ''} Level ${levelRoman[r.level]} (${levelNames[r.level]})'),
            _Fact(Icons.radar_rounded, where),
            const SizedBox(height: 4),
            InkWell(
              onTap: () => showLevelGuide(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.help_outline_rounded, size: 18, color: fg),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text('Apa artinya?',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600, color: fg, decoration: TextDecoration.underline, decorationColor: fg)),
                  ),
                ]),
              ),
            ),
          ]),
        ),
        if (r.status.activity != null || r.status.wind != null || r.status.dangerSector != null) ...[
          const SizedBox(height: 14),
          _ActivityCard(r.status),
        ],
        const SizedBox(height: 22),
        SectionTitle('Yang perlu dilakukan', step: 1, trailing: '$n dari ${items.length}'),
        const SizedBox(height: 4),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: items.isEmpty ? 0 : n / items.length,
            minHeight: 6,
            backgroundColor: C.pucat,
            color: C.bata,
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < items.length; i++)
          _Check(
            text: items[i],
            done: done.contains('$cl.$i'),
            onTap: () => app.toggleCheck(r.kandangId, cl, i),
          ),
        const SizedBox(height: 4),
        const Text('Tanyakan juga ke penyuluh atau BPBD.',
            style: TextStyle(fontSize: 13, color: C.redup)),
        if (groundNeedsChecklist(r.status.groundLevel)) ...[
          const SizedBox(height: 22),
          SectionTitle('Cek tanda longsor', step: 2, trailing: 'Gerakan tanah ${r.status.groundLevel}'),
          const SizedBox(height: 4),
          const Text('Ada salah satu tanda ini? Jauhkan ternak dari lereng dan lapor aparat desa.',
              style: TextStyle(fontSize: 15, color: C.redup)),
          const SizedBox(height: 10),
          for (var i = 0; i < landslideSigns.length; i++)
            _Check(
              text: landslideSigns[i],
              done: done.contains('$landslideChecklistLevel.$i'),
              onTap: () => app.toggleCheck(r.kandangId, landslideChecklistLevel, i),
            ),
        ],
        FutureBuilder<AshInfo?>(
          future: _ash,
          builder: (c, s) => s.data == null ? const SizedBox.shrink() : _AshCard(s.data!),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => app.openChat(kandangId: r.kandangId),
          icon: const Icon(Icons.forum_rounded),
          label: const Text('Tanya SIGAP: cek kondisi'),
        ),
        const SizedBox(height: 26),
        SectionTitle('Kondisi sekitar kandang',
            step: groundNeedsChecklist(r.status.groundLevel) ? 3 : 2),
        const SizedBox(height: 4),
        const SizedBox(height: 12),
        // Cadangan BMKG no. 8: hanya muncul jika ada peringatan cuaca yang berlaku di titik kandang.
        FutureBuilder<List<WeatherWarning>>(
          future: _warn,
          builder: (c, s) => (s.data ?? const []).isEmpty ? const SizedBox.shrink() : _WarningCard(s.data!.first),
        ),
        _ZoneCard(r: r),
        const SizedBox(height: 14),
        if (app.geo != null)
          CameraCard(
            key: ValueKey('cam-${r.volcanoCode}'),
            geo: app.geo!,
            volcanoCode: r.volcanoCode,
            volcanoName: r.volcanoName,
          ),
        FutureBuilder<(QuakeInfo?, List<QuakeInfo>)>(
          future: _quake,
          builder: (c, s) {
            final d = s.data;
            if (d == null) return const SizedBox.shrink();
            final near = d.$2.where((q) => q.time != d.$1?.time).take(3).toList();
            return Column(children: [
              if (d.$1 != null) _QuakeCard(d.$1!),
              if (near.isNotEmpty) _NearQuakes(near),
            ]);
          },
        ),
        FutureBuilder<WeeklyNote?>(
          future: _weekly,
          builder: (c, s) => s.data == null ? const SizedBox.shrink() : _WeeklyCard(s.data!),
        ),
        if (r.recommendationText != null) ...[
          const SizedBox(height: 18),
          SoftCard(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Expanded(
                  child: Text('Rekomendasi resmi PVMBG',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.bata)),
                ),
                if (r.status.reportDate != null)
                  Text(r.status.reportDate!, style: const TextStyle(fontSize: 13, color: C.redup)),
              ]),
              const SizedBox(height: 8),
              Text(
                r.recommendationText!,
                maxLines: _expand ? null : 5,
                overflow: _expand ? null : TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, height: 1.5),
              ),
              TextButton(
                onPressed: () => setState(() => _expand = !_expand),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                child: Text(_expand ? 'Ringkas' : 'Baca selengkapnya'),
              ),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        Text('Data: MAGMA Indonesia, PVMBG · diperbarui ${fmtWib(r.updatedAt)}'
            '${r.status.fromFallback ? ' (data cadangan bawaan aplikasi)' : ''}',
            style: const TextStyle(fontSize: 13, color: C.redup)),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Fact(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 18, color: C.redup)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
        ]),
      );
}

class _Check extends StatelessWidget {
  final String text;
  final bool done;
  final VoidCallback onTap;
  const _Check({required this.text, required this.done, required this.onTap});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: done ? C.bata : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: done ? C.bata : const Color(0xFFE3B9AC), width: 1.5),
                  ),
                  child: done ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(text,
                      style: TextStyle(
                        fontSize: 18,
                        color: done ? C.redup : C.teks,
                        decoration: done ? TextDecoration.lineThrough : null,
                      )),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Kartu pelengkap dari sumber cadangan BMKG (selalu dengan nama sumber dan waktu).
class _QuakeCard extends StatelessWidget {
  final QuakeInfo q;
  const _QuakeCard(this.q);
  @override
  Widget build(BuildContext context) {
    final m = q.magnitude.toStringAsFixed(1).replaceAll('.', ',');
    final dist = q.distanceKm == null ? '' : ' · ${fmtKm(q.distanceKm!)} km dari kandang';
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: SoftCard(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const CircleAvatar(radius: 20, backgroundColor: C.pucat, child: Icon(Icons.waves_rounded, color: C.bata)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Gempa terbaru M$m$dist', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(q.region, style: const TextStyle(fontSize: 15)),
              if (q.felt != null && q.felt!.isNotEmpty)
                Text('Dirasakan: ${q.felt}', style: const TextStyle(fontSize: 15, color: C.redup)),
              const SizedBox(height: 4),
              Text(
                '${q.time != null ? '${fmtWib(q.time!)} · ' : ''}'
                '${q.depthKm != null ? 'kedalaman ${fmtKm(q.depthKm!)} km · ' : ''}Sumber: BMKG',
                style: const TextStyle(fontSize: 13, color: C.redup),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Gempa BMKG dalam 150 km dari kandang (gempa M5+ dan gempa dirasakan).
class _NearQuakes extends StatelessWidget {
  final List<QuakeInfo> list;
  const _NearQuakes(this.list);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SoftCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Gempa lain di sekitar kandang', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            for (final q in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'M${q.magnitude.toStringAsFixed(1).replaceAll('.', ',')}'
                  '${q.distanceKm == null ? '' : ' · ${fmtKm(q.distanceKm!)} km'}'
                  '${q.time == null ? '' : ' · ${fmtWib(q.time!)}'}'
                  '${q.felt == null || q.felt!.isEmpty ? '' : '\nDirasakan: ${q.felt}'}',
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            const Text('Dalam 150 km · Sumber: BMKG', style: TextStyle(fontSize: 13, color: C.redup)),
          ]),
        ),
      );
}

/// Peringatan dini cuaca BMKG yang berlaku di lokasi kandang.
class _WarningCard extends StatelessWidget {
  final WeatherWarning w;
  const _WarningCard(this.w);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFFBEFCF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFE2C26A)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.thunderstorm_rounded, color: Color(0xFF7A5608)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(w.headline,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF7A5608))),
              ),
            ]),
            const SizedBox(height: 6),
            Text('Hujan lebat bisa memicu longsor. Jauhi lereng dan tebing di sekitar kandang.',
                style: const TextStyle(fontSize: 16)),
            const SizedBox(height: 6),
            Text(
              '${w.expires == null ? '' : 'Berlaku sampai ${fmtWib(w.expires!)} · '}Sumber: BMKG',
              style: const TextStyle(fontSize: 13, color: C.redup),
            ),
          ]),
        ),
      );
}

/// Catatan konteks Smithsonian/USGS (bahasa Inggris), tertutup secara bawaan.
class _WeeklyCard extends StatefulWidget {
  final WeeklyNote n;
  const _WeeklyCard(this.n);
  @override
  State<_WeeklyCard> createState() => _WeeklyCardState();
}

class _WeeklyCardState extends State<_WeeklyCard> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: SoftCard(
          onTap: () => setState(() => _open = !_open),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                child: Text('Laporan mingguan Smithsonian/USGS',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              Icon(_open ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: C.redup),
            ]),
            const SizedBox(height: 4),
            Text(widget.n.headline, style: const TextStyle(fontSize: 14, color: C.redup)),
            if (_open) ...[
              const SizedBox(height: 8),
              Text(widget.n.text, style: const TextStyle(fontSize: 15, height: 1.4)),
            ],
            const SizedBox(height: 6),
            const Text('Bahasa Inggris, catatan sementara. Status resmi tetap dari PVMBG.',
                style: TextStyle(fontSize: 13, color: C.redup)),
          ]),
        ),
      );
}

class _AshCard extends StatelessWidget {
  final AshInfo a;
  const _AshCard(this.a);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: const Color(0xFFEDE6E2),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFB9A8A0)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.cloud_rounded, color: C.coklat),
              SizedBox(width: 8),
              Expanded(child: Text('Panduan hujan abu', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 6),
            Text(
              'Ada laporan abu vulkanik ${fmtWib(a.issued)}'
              '${(a.ashHeightM ?? 0) > 0 ? ', tinggi abu sekitar ${a.ashHeightM} m di atas puncak' : ''}.'
              '${arahAbu(a.direction) == null ? '' : ' Arah abu saat itu: ${arahAbu(a.direction)}.'}',
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 10),
            for (final s in ashSteps)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Padding(padding: EdgeInsets.only(top: 9), child: CircleAvatar(radius: 3.5, backgroundColor: C.coklat)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s, style: const TextStyle(fontSize: 17))),
                ]),
              ),
            const Text('Pakai masker saat mengurus ternak.', style: TextStyle(fontSize: 15, color: C.redup)),
          ]),
        ),
      );
}

/// PRD B1/C1: tingkat KRB resmi + keterangan zona, kerentanan gerakan tanah,
/// dan catatan pemodelan sementara (bukan KRB).
class _ZoneCard extends StatelessWidget {
  final RiskResult r;
  const _ZoneCard({required this.r});
  @override
  Widget build(BuildContext context) {
    final s = r.status;
    if (s.fromFallback && s.krbLevel == null && s.groundLevel == null) return const SizedBox.shrink();
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Expanded(
            child: Text('Zona di titik kandang', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.bata)),
          ),
          Text(krbLabel(s.krbLevel, inZone: s.inZone), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        if (s.zoneRemark != null) ...[
          const SizedBox(height: 6),
          Text('Kawasan ini ${s.zoneRemark}.', style: const TextStyle(fontSize: 16, height: 1.45)),
        ],
        if (s.groundLevel != null) ...[
          const SizedBox(height: 10),
          Text('Gerakan tanah: ${s.groundLevel}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          if (s.groundRemark != null)
            Text(s.groundRemark!.replaceAll(RegExp(r'\*+$'), ''),
                maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: C.redup, height: 1.4)),
        ],
        if (s.advisoryRemark != null) ...[
          const SizedBox(height: 10),
          Text('Catatan pemodelan (bukan KRB resmi): ${s.advisoryRemark}',
              style: const TextStyle(fontSize: 14, color: C.redup, fontStyle: FontStyle.italic)),
        ],
        const SizedBox(height: 6),
        const Text('Sumber: peta KRB dan zona kerentanan PVMBG (my-location).', style: TextStyle(fontSize: 13, color: C.redup)),
      ]),
    );
  }
}

/// Arah abu dari VONA (bahasa Inggris) diterjemahkan kata per kata, bukan diperkirakan.
String? arahAbu(String? s) {
  if (s == null) return null;
  final m = RegExp(r'to (northeast|northwest|southeast|southwest|north|south|east|west)\b', caseSensitive: false)
      .firstMatch(s);
  if (m == null) return null;
  return const {
    'north': 'utara', 'south': 'selatan', 'east': 'timur', 'west': 'barat',
    'northeast': 'timur laut', 'northwest': 'barat laut', 'southeast': 'tenggara', 'southwest': 'barat daya',
  }[m.group(1)!.toLowerCase()];
}

/// Kondisi gunung dari laporan aktivitas resmi PVMBG, dikutip apa adanya.
class _ActivityCard extends StatefulWidget {
  final KandangStatus s;
  const _ActivityCard(this.s);
  @override
  State<_ActivityCard> createState() => _ActivityCardState();
}

class _ActivityCardState extends State<_ActivityCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final waktu = [
      if (s.reportDate != null) fmtTanggal(s.reportDate!),
      if (s.reportPeriod != null) 'pukul ${s.reportPeriod!.replaceAll(':', '.')}',
    ].join(', ');
    return SoftCard(
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.landscape_rounded, color: C.bata),
          SizedBox(width: 8),
          Expanded(child: Text('Kondisi gunung', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700))),
        ]),
        if (s.activity != null) _baris('Terlihat', s.activity!),
        if (s.wind != null) _baris('Angin', _kapital(s.wind!)),
        if (s.dangerSector != null) _baris('Hindari', s.dangerSector!, bahaya: true),
        if (_open && s.quakes.isNotEmpty) _baris('Gempa gunung', s.quakes.join('\n')),
        const SizedBox(height: 10),
        Text('Laporan PVMBG${waktu.isEmpty ? '' : ' $waktu'}. Kondisi bisa berubah.',
            style: const TextStyle(fontSize: 14, color: C.redup)),
        if (s.quakes.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => _open = !_open),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
            child: Text(_open ? 'Ringkas' : 'Lihat gempa gunung'),
          ),
      ]),
    );
  }

  static String _kapital(String t) => t.isEmpty ? t : t[0].toUpperCase() + t.substring(1);

  Widget _baris(String label, String isi, {bool bahaya = false}) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: bahaya ? C.merah : C.redup)),
          const SizedBox(height: 2),
          Text(isi, style: const TextStyle(fontSize: 16, height: 1.4)),
        ]),
      );
}
