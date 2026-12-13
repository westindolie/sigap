import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../core/config.dart';
import '../core/theme.dart';
import '../data/geo_repository.dart';
import '../data/models/geo_extras.dart';
import 'common.dart';

/// PRD C1: tanda bahaya longsor, untuk kerentanan Menengah atau Tinggi. Konten statis.
const landslideSigns = [
  'Retakan baru di tanah sekitar kandang',
  'Mata air tiba-tiba keruh',
  'Pohon atau tiang listrik miring',
  'Suara gemuruh dari arah lereng',
];

/// Nomor "level" khusus di tabel checklist_progress untuk tanda longsor.
const landslideChecklistLevel = 9;

/// Gambar kamera: indikator selama memuat, foto tersimpan bila gagal, ketuk untuk coba lagi.
class CameraImage extends StatefulWidget {
  final GeoRepository geo;
  final CameraFrame frame;
  final BoxFit fit;
  const CameraImage({super.key, required this.geo, required this.frame, this.fit = BoxFit.cover});
  @override
  State<CameraImage> createState() => _CameraImageState();
}

class _CameraImageState extends State<CameraImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.geo.cachedImage(widget.frame);
    if (_bytes == null) _load();
  }

  @override
  void didUpdateWidget(CameraImage old) {
    super.didUpdateWidget(old);
    if (old.frame.url != widget.frame.url) {
      // Foto lama tetap tampil selama yang baru diunduh.
      if (old.frame.id != widget.frame.id) _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final url = widget.frame.url;
    if (_failed) setState(() => _failed = false);
    final b = await widget.geo.imageBytes(widget.frame);
    if (!mounted || url != widget.frame.url) return;
    setState(() {
      if (b != null) _bytes = b;
      _failed = b == null && _bytes == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Image.memory(_bytes!, fit: widget.fit, gaplessPlayback: true,
          errorBuilder: (_, _, _) => const _ImgFail(null));
    }
    if (_failed) return _ImgFail(_load);
    return const ColoredBox(
      color: C.coklat,
      child: Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(strokeWidth: 2.6, color: Colors.white),
          SizedBox(height: 10),
          Text('Mengambil foto...', style: TextStyle(color: C.pucat, fontSize: 14)),
        ]),
      ),
    );
  }
}

class _ImgFail extends StatelessWidget {
  final VoidCallback? retry;
  const _ImgFail(this.retry);
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: retry,
        child: ColoredBox(
          color: C.coklat,
          child: Center(
            child: Text(retry == null ? 'Foto tidak bisa dimuat' : 'Foto tidak bisa dimuat\nKetuk untuk coba lagi',
                textAlign: TextAlign.center, style: const TextStyle(color: C.pucat, fontSize: 15)),
          ),
        ),
      );
}

/// PRD Fitur A: kartu "Foto terbaru puncak" di Detail Tindakan.
/// Disembunyikan bila gunung tidak punya kamera.
class CameraCard extends StatefulWidget {
  final GeoRepository geo;
  final String volcanoCode;
  final String volcanoName;
  const CameraCard({super.key, required this.geo, required this.volcanoCode, required this.volcanoName});
  @override
  State<CameraCard> createState() => _CameraCardState();
}

class _CameraCardState extends State<CameraCard> {
  CameraSet? _set;
  int _i = 0;
  DateTime? _lastReload;
  bool _reloading = false;
  Timer? _tick;
  final _page = PageController();

  @override
  void initState() {
    super.initState();
    widget.geo.cameras(widget.volcanoCode).then((s) {
      if (mounted) setState(() => _set = s);
    });
    // Perbarui label "diambil N menit lalu".
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _page.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final now = DateTime.now();
    if (_lastReload != null && now.difference(_lastReload!).inSeconds < Config.cameraReloadSec) {
      final wait = Config.cameraReloadSec - now.difference(_lastReload!).inSeconds;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Tunggu $wait detik sebelum memuat ulang foto')));
      return;
    }
    _lastReload = now;
    setState(() => _reloading = true);
    final f = _set!.frames[_i];
    final nf = await widget.geo.reloadCamera(widget.volcanoCode, f);
    if (!mounted) return;
    setState(() {
      _reloading = false;
      if (nf != null) _set!.frames[_i] = nf;
    });
    if (nf == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Foto terbaru belum bisa diambil')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _set;
    if (s == null) {
      return const Padding(
        padding: EdgeInsets.only(bottom: 18),
        child: SizedBox(height: 4, child: LinearProgressIndicator(color: C.bata, backgroundColor: C.pucat)),
      );
    }
    if (s.frames.isEmpty) return const SizedBox.shrink();
    final f = s.frames[_i.clamp(0, s.frames.length - 1)];
    final stale = f.isStale();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: SoftCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.photo_camera_rounded, color: C.bata),
            const SizedBox(width: 8),
            const Expanded(
              child: Text('Foto terbaru puncak', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            IconButton(
              tooltip: 'Muat ulang foto',
              onPressed: _reloading || s.offline ? null : _reload,
              icon: _reloading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                  : const Icon(Icons.refresh_rounded, color: C.bata),
            ),
          ]),
          const SizedBox(height: 6),
          AspectRatio(
            aspectRatio: 16 / 10,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: PageView.builder(
                controller: _page,
                itemCount: s.frames.length,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (c, i) {
                  final fr = s.frames[i];
                  final st = fr.isStale();
                  return GestureDetector(
                    onTap: () => Navigator.pushNamed(context, '/camera',
                        arguments: CameraArgs(widget.geo, widget.volcanoName, s.frames, i)),
                    child: Stack(fit: StackFit.expand, children: [
                      Opacity(opacity: st ? 0.45 : 1, child: CameraImage(geo: widget.geo, frame: fr)),
                      if (st)
                        const Center(
                          child: _Badge('Kamera mungkin bermasalah', bg: C.merah),
                        ),
                      Positioned(
                        left: 8,
                        top: 8,
                        child: _Badge(fr.sensorLabel, bg: const Color(0xCC2B1A16)),
                      ),
                      const Positioned(
                        right: 8,
                        bottom: 8,
                        child: Icon(Icons.zoom_out_map_rounded, color: Colors.white, size: 22),
                      ),
                    ]),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: Text(
                '${agoText(f.capturedAt)}${f.capturedAt != null ? ' (${fmtWib(f.capturedAt!)})' : ''}'
                '${s.offline ? ' · foto tersimpan, offline' : ''}',
                style: TextStyle(fontSize: 15, color: stale ? C.merah : C.redup, fontWeight: stale ? FontWeight.w600 : null),
              ),
            ),
            if (s.frames.length > 1)
              Text('${_i + 1}/${s.frames.length}', style: const TextStyle(fontSize: 15, color: C.redup)),
          ]),
          if (f.isThermal)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Warna terang = suhu lebih tinggi', style: TextStyle(fontSize: 14, color: C.redup)),
            ),
          if (s.frames.length > 1)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Geser foto untuk kamera lain', style: TextStyle(fontSize: 13, color: C.redup)),
            ),
          const SizedBox(height: 2),
          const Text('Foto berkala, bukan video.',
              style: TextStyle(fontSize: 13, color: C.redup)),
        ]),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String text;
  final Color bg;
  const _Badge(this.text, {required this.bg});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
      );
}

class CameraArgs {
  final GeoRepository geo;
  final String volcanoName;
  final List<CameraFrame> frames;
  final int index;
  const CameraArgs(this.geo, this.volcanoName, this.frames, this.index);
}

/// Label kecil KRB dan gerakan tanah di kartu kandang.
class GeoTags extends StatelessWidget {
  final int? krbLevel;
  final bool? inZone;
  final String? groundLevel;
  const GeoTags({super.key, this.krbLevel, this.inZone, this.groundLevel});

  @override
  Widget build(BuildContext context) {
    final krb = krbLabel(krbLevel, inZone: inZone);
    final gm = groundLevel;
    final gmHigh = groundNeedsChecklist(gm);
    return Wrap(spacing: 6, runSpacing: 6, children: [
      _Tag(krb, danger: krbLevel != null && krbLevel! >= 2),
      if (gm != null && gm.trim().isNotEmpty) _Tag('Gerakan tanah: $gm', danger: gmHigh),
    ]);
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final bool danger;
  const _Tag(this.text, {required this.danger});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: danger ? const Color(0xFFFBE3D4) : const Color(0xFFEFE3DE),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(text,
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w600, color: danger ? const Color(0xFF9E4313) : C.redup)),
      );
}

/// PRD C2: kartu "Laporan gerakan tanah terdekat" di Beranda.
class GroundNearCard extends StatelessWidget {
  final AppController app;
  final NearGround n;
  const GroundNearCard({super.key, required this.app, required this.n});

  @override
  Widget build(BuildContext context) {
    final k = app.byId(n.kandangId);
    final g = n.report;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        color: const Color(0xFFFBF0E6),
        onTap: () => Navigator.pushNamed(context, '/ground', arguments: n),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.landslide_rounded, color: Color(0xFF9E4313)),
            SizedBox(width: 8),
            Expanded(
              child: Text('Laporan gerakan tanah terdekat',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF9E4313))),
            ),
          ]),
          const SizedBox(height: 8),
          Text(g.title, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            'Kec. ${g.place} · ${g.time != null ? fmtWib(g.time!) : '-'} · '
            '${fmtKm(n.distanceKm)} km dari ${k?.nama ?? 'kandang'}',
            style: const TextStyle(fontSize: 14, color: C.redup),
          ),
          const SizedBox(height: 8),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('Baca laporan  >', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: C.bata)),
          ),
        ]),
      ),
    );
  }
}
