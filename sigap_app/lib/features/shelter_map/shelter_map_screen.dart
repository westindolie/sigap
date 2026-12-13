import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../core/theme.dart';
import '../../data/models/kandang.dart';
import '../../data/models/shelter.dart';
import '../../widgets/common.dart';
import '../../widgets/map_bits.dart';
import '../../widgets/nav_bar.dart';

/// Peta penampungan: titik kandang, lingkaran radius bahaya, penampungan, garis rute.
class ShelterMapScreen extends ConsumerStatefulWidget {
  final int? kandangId;
  const ShelterMapScreen({super.key, this.kandangId});
  @override
  ConsumerState<ShelterMapScreen> createState() => _MapState();
}

class _Route {
  final List<LatLng> points;
  final double? km;
  final int? minutes;
  const _Route(this.points, {this.km, this.minutes});
}

class _MapState extends ConsumerState<ShelterMapScreen> {
  final _map = MapController();
  List<ShelterOption> _list = [];
  int _sel = 0;
  _Route? _route;
  bool _routing = false;
  bool _loaded = false;
  bool _mapReady = false;
  Kandang? _k;

  @override
  void initState() {
    super.initState();
    final app = ref.read(appProvider);
    _k = widget.kandangId == null ? app.worst : app.byId(widget.kandangId!);
    if (_k != null) {
      app.sheltersFor(_k!).then((l) {
        if (!mounted) return;
        setState(() {
          _list = l;
          _loaded = true;
        });
        _fit();
        _loadRoute();
      });
    }
  }

  ShelterOption? get _s => _list.isEmpty ? null : _list[_sel];

  /// Rute jalan dari server publik OSRM. Gagal: garis lurus putus-putus.
  Future<void> _loadRoute() async {
    final s = _s, k = _k;
    if (s == null || k == null) return;
    setState(() {
      _routing = true;
      _route = _Route([LatLng(k.lat, k.lng), LatLng(s.shelter.lat, s.shelter.lng)]);
    });
    try {
      final r = await Dio(BaseOptions(connectTimeout: const Duration(seconds: 8), receiveTimeout: const Duration(seconds: 12)))
          .get<Map<String, dynamic>>(
              'https://router.project-osrm.org/route/v1/driving/${k.lng},${k.lat};${s.shelter.lng},${s.shelter.lat}',
              queryParameters: {'overview': 'full', 'geometries': 'geojson'});
      final route = (r.data?['routes'] as List?)?.firstOrNull as Map<String, dynamic>?;
      if (route != null && mounted && _s == s) {
        final coords = (route['geometry']['coordinates'] as List)
            .map((p) => LatLng((p[1] as num).toDouble(), (p[0] as num).toDouble()))
            .toList();
        setState(() => _route = _Route(coords,
            km: (route['distance'] as num) / 1000, minutes: ((route['duration'] as num) / 60).round()));
        _fit();
      }
    } catch (_) {/* tetap garis lurus */}
    if (mounted) setState(() => _routing = false);
  }

  void _fit() {
    final k = _k, s = _s;
    if (k == null) return;
    final r = ref.read(appProvider).result(k.id);
    final pts = [
      LatLng(k.lat, k.lng),
      if (s != null) LatLng(s.shelter.lat, s.shelter.lng),
      if (r != null) LatLng(r.status.volcanoLat, r.status.volcanoLng),
      // Rute jalan bisa memutar jauh: ikutkan supaya garisnya tidak keluar layar.
      ...?_route?.points,
    ];
    if (pts.length < 2 || !_mapReady) return;
    _map.fitCamera(CameraFit.bounds(
      bounds: LatLngBounds.fromPoints(pts),
      padding: const EdgeInsets.fromLTRB(72, 128, 72, 56),
    ));
  }

  Future<void> _navigate() async {
    final k = _k, s = _s;
    if (k == null || s == null) return;
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1'
        '&origin=${k.lat},${k.lng}&destination=${s.shelter.lat},${s.shelter.lng}&travelmode=driving');
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final k = _k;
    if (k == null) {
      return const Scaffold(
        bottomNavigationBar: SigapNavBar(current: NavTab.map),
        body: Center(child: Text('Tambah kandang dulu untuk melihat peta.')),
      );
    }
    final r = app.result(k.id);
    final s = _s;
    final top = MediaQuery.of(context).padding.top + 8; // padding sudah memuat pita simulasi
    return Scaffold(
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: LatLng(k.lat, k.lng),
                initialZoom: 12,
                onMapReady: () => Future.delayed(const Duration(milliseconds: 100), () {
                  if (!mounted) return;
                  _mapReady = true;
                  _fit();
                }),
              ),
              children: [
                osmTiles(),
                if (r != null) dangerCircle(r.status),
                if (_route != null)
                  PolylineLayer(polylines: [
                    Polyline(
                      points: _route!.points,
                      color: C.bata,
                      strokeWidth: _route!.km == null ? 4 : 5,
                      pattern: _route!.km == null ? StrokePattern.dashed(segments: const [6, 8]) : const StrokePattern.solid(),
                    ),
                  ]),
                MarkerLayer(markers: [
                  if (r != null) volcanoMarker(r.status),
                  for (var i = 0; i < _list.length; i++)
                    shelterMarker(LatLng(_list[i].shelter.lat, _list[i].shelter.lng), best: i == _sel),
                  kandangMarker(LatLng(k.lat, k.lng), k.nama),
                ]),
                const Align(alignment: Alignment.bottomLeft, child: OsmAttribution()),
              ],
            ),
            Positioned(
              top: top,
              left: 16,
              right: 16,
              child: Row(children: [
                IconButton.filled(
                  onPressed: () => Navigator.maybePop(context),
                  style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.teks, minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                    alignment: Alignment.centerLeft,
                    // Huruf besar: dikecilkan agar angka radius tetap terbaca utuh.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                      r == null
                          ? k.nama
                          : r.radiusKm == null
                              ? '${r.volcanoName}: radius tidak tercantum'
                              : 'Radius ${r.volcanoName} · ${fmtKm(r.radiusKm!)} km',
                      maxLines: 1,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                    ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton.filled(
                  tooltip: 'Tampilkan semua',
                  onPressed: _fit,
                  style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.bata, minimumSize: const Size(48, 48)),
                  icon: const Icon(Icons.center_focus_strong_rounded),
                ),
              ]),
            ),
          ]),
        ),
        _sheet(context, app.penyuluh, s, r?.status.dangerSector),
      ]),
    );
  }

  Widget _sheet(BuildContext context, String penyuluh, ShelterOption? s, [String? sektor]) {
    final route = _route;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [BoxShadow(color: Color(0x1F591F14), blurRadius: 24, offset: Offset(0, -8))],
      ),
      padding: EdgeInsets.fromLTRB(24, 14, 24, 14 + MediaQuery.of(context).padding.bottom),
      child: s == null
          ? _loaded
              ? _kosong(context, penyuluh)
              : const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
          : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_sel == 0 ? 'Terdekat di luar bahaya' : 'Penampungan pilihan',
                  style: const TextStyle(fontSize: 15, color: C.redup)),
              const SizedBox(height: 2),
              Text(s.shelter.nama, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              _dot(
                route?.km != null
                    ? '${fmtKm(route!.km!)} km lewat jalan · sekitar ${route.minutes} menit'
                    : '${fmtKm(s.distanceKm)} km garis lurus${_routing ? ' · mencari rute...' : ''}',
                C.hijau,
              ),
              _dot(s.outsideRadius ? 'Di luar radius bahaya' : 'DI DALAM radius bahaya, pilih yang lain',
                  s.outsideRadius ? C.hijau : C.merah),
              _dot('Kapasitas ${s.shelter.kapasitasEkor} ekor · data contoh', C.redup),
              if (sektor != null) _dot(ringkasSektor(sektor), C.merah),
              if (_list.length > 1) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _list.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (c, i) => ChoiceChip(
                      label: Text('${i + 1}. ${fmtKm(_list[i].distanceKm)} km${_list[i].outsideRadius ? '' : ' (bahaya)'}',
                          style: const TextStyle(fontSize: 14)),
                      selected: i == _sel,
                      onSelected: (_) {
                        setState(() => _sel = i);
                        _fit();
                        _loadRoute();
                      },
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(children: [
                IconButton.filled(
                  tooltip: 'Hubungi penyuluh',
                  onPressed: () => callNumber(context, penyuluh),
                  style: IconButton.styleFrom(backgroundColor: C.pucat, foregroundColor: C.bata, minimumSize: const Size(58, 58)),
                  icon: const Icon(Icons.call_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: _navigate, child: const FittedBox(fit: BoxFit.scaleDown, child: Text('Buka Rute', maxLines: 1)))),
              ]),
            ]),
    );
  }

  Widget _kosong(BuildContext context, String penyuluh) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Belum ada data penampungan di wilayah ini',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text('Tanyakan lokasi penampungan terdekat ke BPBD atau penyuluh setempat.',
            style: TextStyle(fontSize: 16, color: C.redup)),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => callNumber(context, penyuluh), child: const Text('Hubungi Penyuluh')),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: () => callNumber(context, '112'), child: const Text('Darurat 112')),
      ]);

  Widget _dot(String t, Color c) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(children: [
          CircleAvatar(radius: 4, backgroundColor: c),
          const SizedBox(width: 10),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 16))),
        ]),
      );
}

/// Versi pendek kalimat sektor untuk layar peta: hanya mengutip arah yang tertulis.
/// Kalimat lengkapnya ada di halaman kandang.
String ringkasSektor(String s) {
  const a = '(?:utara|selatan|timur|barat|tenggara|daya|laut)';
  final m = RegExp('sektor ($a(?:[ -]$a)*)', caseSensitive: false).firstMatch(s);
  return m == null ? 'Ada sektor bahaya, lihat halaman kandang' : 'Hindari sektor ${m.group(1)} (PVMBG)';
}
