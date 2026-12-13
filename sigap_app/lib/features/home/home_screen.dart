import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../core/foto.dart';
import '../../core/theme.dart';
import '../../data/models/kandang.dart';
import '../../domain/checklist.dart';
import '../../domain/risk_engine.dart';
import '../../widgets/common.dart';
import '../../widgets/geo_cards.dart';
import '../../widgets/nav_bar.dart';
import '../tanya_sigap/presentation/tanya_screens.dart';

class HomeScreen extends AppView {
  const HomeScreen({super.key});

  @override
  Widget buildView(BuildContext context, AppController app) {
    final w = app.worst;
    final wr = w == null ? null : app.result(w.id);
    return Scaffold(
      bottomNavigationBar: const SigapNavBar(current: NavTab.home),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: C.bata,
          onRefresh: app.refresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, app.simActive ? 28 : 12, 20, 24),
            children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // Tanggal hari ini, bukan sapaan: peternak tahu status ini untuk hari apa.
                    Text(DateFormat('EEEE, d MMMM', 'id_ID').format(DateTime.now()),
                        style: const TextStyle(fontSize: 16, color: C.redup)),
                    const SizedBox(height: 4),
                    const Text('Kandangmu hari ini', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
                  ]),
                ),
                _TopButton(
                  tooltip: 'Muat ulang',
                  onPressed: app.loading ? null : app.refresh,
                  icon: app.loading
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                      : const Icon(Icons.refresh_rounded),
                ),
                const SizedBox(width: 8),
                _TopButton(
                  tooltip: 'Pengaturan',
                  onPressed: () => Navigator.pushNamed(context, '/settings'),
                  icon: const Icon(Icons.settings_rounded),
                ),
              ]),
              if (app.error != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF6D0CC), borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    const Icon(Icons.cloud_off_rounded, color: C.merah),
                    const SizedBox(width: 10),
                    Expanded(child: Text(app.error!, style: const TextStyle(fontSize: 15, color: C.merah))),
                  ]),
                ),
              ],
              if (app.locationGranted != true || app.notifGranted != true) ...[
                const SizedBox(height: 10),
                _PermNote(app),
              ],
              const SizedBox(height: 18),
              if (app.kandang.isEmpty) _Empty() else ...[
                _VolcanoCard(app: app, k: w!, r: wr),
                const SizedBox(height: 14),
                // Tinggi tiga kotak pintasan selalu sama, juga saat huruf besar.
                IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _Quick(icon: Icons.map_rounded, title: 'Peta', sub: 'penampungan', onTap: () => Navigator.pushNamed(context, '/map', arguments: w.id)),
                  const SizedBox(width: 10),
                  _Quick(icon: Icons.checklist_rounded, title: 'Checklist', sub: 'tindakan', onTap: () => Navigator.pushNamed(context, '/detail', arguments: w.id)),
                  const SizedBox(width: 10),
                  _Quick(icon: Icons.call_rounded, title: 'Kontak', sub: 'penyuluh', onTap: () => callNumber(context, app.penyuluh)),
                ])),
                const SizedBox(height: 14),
                TanyaHomeCard(app: app),
                for (final n in app.nearGround.take(3)) GroundNearCard(app: app, n: n),
                if (app.nearGround.isNotEmpty) const SizedBox(height: 10),
                SectionTitle('Kandang saya', trailing: '${app.kandang.length} kandang'),
                const SizedBox(height: 2),
                const SizedBox(height: 10),
                for (final k in app.kandang) _KandangCard(app: app, k: k),
              ],
              const SizedBox(height: 8),
              const Text(disclaimer, style: TextStyle(fontSize: 13, color: C.redup, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  const _TopButton({required this.tooltip, required this.onPressed, required this.icon});
  @override
  Widget build(BuildContext context) => IconButton.filled(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
            backgroundColor: Colors.white, foregroundColor: C.bata, minimumSize: const Size(48, 48)),
        icon: icon,
      );
}

class _PermNote extends StatelessWidget {
  final AppController app;
  const _PermNote(this.app);
  @override
  Widget build(BuildContext context) {
    final off = [
      if (app.locationGranted != true) 'lokasi (peringatan "Jangan Naik")',
      if (app.notifGranted != true) 'notifikasi',
    ];
    return InkWell(
      onTap: app.requestPermissions,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFBEFCF), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.info_outline_rounded, color: Color(0xFF7A5608)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Izin ${off.join(' dan ')} belum aktif. Ketuk untuk menyalakan.',
                style: const TextStyle(fontSize: 14, color: Color(0xFF7A5608))),
          ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          const MountainIcon(size: 64),
          const SizedBox(height: 14),
          const Text('Belum ada kandang', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          const Text('Tandai letak kandangmu di peta.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: C.redup)),
          const SizedBox(height: 18),
          FilledButton(onPressed: () => Navigator.pushNamed(context, '/add'), child: const Text('Tambah Kandang')),
        ]),
      );
}

class _VolcanoCard extends StatelessWidget {
  final AppController app;
  final Kandang k;
  final RiskResult? r;
  const _VolcanoCard({required this.app, required this.k, required this.r});

  @override
  Widget build(BuildContext context) {
    final r = this.r;
    final foto = fotoGunung(r?.volcanoName);
    final tags = <String>[
      if (r != null && app.offline.contains(k.id)) 'OFFLINE',
      if (r != null && r.status.fromFallback) 'DATA CADANGAN',
      if (r != null && r.status.stale && !r.status.fromFallback) 'DATA LAMA',
      if (r != null && r.isSimulated) 'SIMULASI',
    ];
    return Container(
      decoration: BoxDecoration(color: C.bata, borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 168,
          child: Stack(children: [
            if (foto != null) ...[
              Positioned.fill(child: Image.asset(foto, fit: BoxFit.cover, excludeFromSemantics: true)),
              // Gelap di kiri dan bawah, tempat tulisan berada.
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [Color(0xF26B2419), Color(0xB36B2419), Color(0x334A1A12)]),
                  ),
                ),
              ),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.center, end: Alignment.bottomCenter, colors: [Color(0x004A1A12), Color(0xCC4A1A12)]),
                  ),
                ),
              ),
            ] else ...[
              Positioned(right: -40, top: 30, child: Container(width: 220, height: 220, decoration: const BoxDecoration(color: C.bataTua, shape: BoxShape.circle))),
              Positioned(right: 30, top: 64, child: ClipPath(clipper: TriangleClipper(), child: Container(width: 130, height: 108, color: C.coklat))),
              Positioned(right: -6, top: 94, child: ClipPath(clipper: TriangleClipper(), child: Container(width: 96, height: 78, color: C.terakota))),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Gunung terdekat', style: TextStyle(fontSize: 14, color: C.pucat)),
                const SizedBox(height: 2),
                Text(r?.volcanoName ?? '-',
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 8),
                if (r != null)
                  Row(children: [
                    LevelChip(r.level),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => showLevelGuide(context),
                      borderRadius: BorderRadius.circular(20),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.help_outline_rounded, size: 18, color: C.pucat),
                          SizedBox(width: 4),
                          Text('Apa artinya?',
                              style: TextStyle(
                                  fontSize: 14, color: C.pucat, decoration: TextDecoration.underline, decorationColor: C.pucat)),
                        ]),
                      ),
                    ),
                  ])
                else
                  const Text('Memuat...', style: TextStyle(color: C.pucat)),
                const Spacer(),
                if (r != null)
                  Text(
                    'Diperbarui ${fmtWib(r.updatedAt)} · MAGMA${tags.isEmpty ? '' : ' · ${tags.join(' · ')}'}',
                    style: const TextStyle(fontSize: 13, color: C.pucat),
                  ),
              ]),
            ),
          ]),
        ),
        if (r != null) _DecisionStrip(k: k, r: r),
      ]),
    );
  }
}

/// Jawaban utama layar: kandang paling berisiko harus diapakan.
class _DecisionStrip extends StatelessWidget {
  final Kandang k;
  final RiskResult r;
  const _DecisionStrip({required this.k, required this.r});
  @override
  Widget build(BuildContext context) {
    final (bg, fg, ic) = decisionColors(r.decision);
    return Material(
      color: bg,
      child: InkWell(
        onTap: () => Navigator.pushNamed(context, '/detail', arguments: k.id),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(children: [
            CircleAvatar(radius: 22, backgroundColor: ic, child: Icon(decisionIcon(r.decision), color: Colors.white)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Untuk ${k.nama}:', style: TextStyle(fontSize: 14, color: fg)),
                Text(decisionHeadline(r.decision),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: fg, height: 1.25)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: fg, size: 30, semanticLabel: 'Lihat langkah'),
          ]),
        ),
      ),
    );
  }
}

class _Quick extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _Quick({required this.icon, required this.title, required this.sub, required this.onTap});
  @override
  Widget build(BuildContext context) => Expanded(
        child: SoftCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 16, backgroundColor: C.pucat, child: Icon(icon, size: 18, color: C.bata)),
            const SizedBox(height: 6),
            // Huruf besar: judul dikecilkan agar muat, jangan sampai satu kata terpotong.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(title, maxLines: 1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(sub, maxLines: 1, style: const TextStyle(fontSize: 13, color: C.redup)),
            ),
          ]),
        ),
      );
}

class _KandangCard extends StatelessWidget {
  final AppController app;
  final Kandang k;
  const _KandangCard({required this.app, required this.k});

  /// Langkah berikut yang belum dicentang; null = semua sudah dicentang.
  String? _next(RiskResult r) {
    final done = app.checks(k.id);
    final cl = checklistLevelFor(r.decision);
    final items = checklist[cl] ?? const [];
    for (var i = 0; i < items.length; i++) {
      if (!done.contains('$cl.$i')) return items[i];
    }
    return null;
  }

  Widget _info(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          Icon(i, size: 18, color: C.redup),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 15, color: C.redup))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final r = app.result(k.id);
    final radiusLabel = r == null
        ? ''
        : r.inRadius == true
            ? 'Di dalam radius'
            : r.inRadius == null
                ? (r.inZone == true ? 'Di zona rawan' : 'Radius tidak diketahui')
                : 'Di luar radius';
    final next = r == null ? null : _next(r);
    final accent = r == null ? C.garis : decisionColors(r.decision).$3;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        padding: EdgeInsets.zero,
        onTap: () => Navigator.pushNamed(context, '/detail', arguments: k.id),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(children: [
              Positioned(left: 0, top: 0, bottom: 0, width: 7, child: ColoredBox(color: accent)),
              Padding(
                  padding: const EdgeInsets.fromLTRB(21, 14, 14, 14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Text(k.nama, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                      ),
                      if (r != null) ...[const SizedBox(width: 8), DecisionPill(r.decision)],
                    ]),
                    const SizedBox(height: 4),
                    if (r == null)
                      _info(Icons.hourglass_empty_rounded, '${k.totalTernak} ekor · memuat status...')
                    else ...[
                      _info(Icons.landscape_rounded,
                          '${r.volcanoName} Level ${levelRoman[r.level]} (${levelNames[r.level]}) · ${fmtKm(r.distanceKm)} km'),
                      _info(Icons.radar_rounded, radiusLabel),
                      _info(Icons.pets_rounded, '${k.totalTernak} ekor ternak'),
                      if (!r.status.fromFallback) ...[
                        const SizedBox(height: 8),
                        GeoTags(krbLevel: r.status.krbLevel, inZone: r.inZone, groundLevel: r.status.groundLevel),
                      ],
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                        decoration: BoxDecoration(
                          color: next == null ? const Color(0xFFDDEBD9) : C.krem,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(children: [
                          Icon(next == null ? Icons.task_alt_rounded : Icons.arrow_forward_rounded,
                              size: 20, color: next == null ? C.hijau : C.bata),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(next == null ? 'Semua langkah sudah dicentang' : 'Langkah berikutnya',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: next == null ? const Color(0xFF2F6A2C) : C.redup)),
                              if (next != null)
                                Text(next, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: C.redup),
                        ]),
                      ),
                    ],
                  ]),
              ),
          ]),
        ),
      ),
    );
  }
}
