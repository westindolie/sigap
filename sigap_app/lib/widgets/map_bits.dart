import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/theme.dart';
import '../data/models/kandang_status.dart';
import 'common.dart';

/// Tile OpenStreetMap (gratis, tanpa API key). Atribusi wajib ditampilkan.
TileLayer osmTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'id.sigap.app',
      maxZoom: 19,
    );

/// Lingkaran radius bahaya berpusat di puncak gunung.
CircleLayer dangerCircle(KandangStatus s) => CircleLayer(circles: [
      if (s.radiusKm != null)
        CircleMarker(
          point: LatLng(s.volcanoLat, s.volcanoLng),
          radius: s.radiusKm! * 1000,
          useRadiusInMeter: true,
          color: C.terakota.withValues(alpha: .18),
          borderColor: C.bata,
          borderStrokeWidth: 2,
        ),
    ]);

Marker volcanoMarker(KandangStatus s) => Marker(
      point: LatLng(s.volcanoLat, s.volcanoLng),
      width: 150,
      height: 66,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ClipPath(
          clipper: TriangleClipper(),
          child: Container(width: 40, height: 32, color: C.bataTua),
        ),
        const SizedBox(height: 4),
        _Label(s.volcanoName),
      ]),
    );

Marker kandangMarker(LatLng p, String nama) => Marker(
      point: p,
      width: 160,
      height: 74,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _Label(nama),
        const SizedBox(height: 4),
        const CenterPin(size: 34),
      ]),
    );

Marker shelterMarker(LatLng p, {bool best = false}) => Marker(
      point: p,
      width: 42,
      height: 42,
      child: Container(
        decoration: BoxDecoration(
          color: best ? C.hijau : const Color(0xFF7FA97B),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x441A3A18), blurRadius: 10, offset: Offset(0, 4))],
        ),
        alignment: Alignment.center,
        child: const Text('P', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
      ),
    );

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Color(0x22591F14), blurRadius: 8)],
        ),
        child: Text(text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.teks)),
      );
}

/// Pin titik kandang (lingkaran bata dengan titik putih).
class CenterPin extends StatelessWidget {
  final double size;
  const CenterPin({super.key, this.size = 36});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: C.bata,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: C.bata.withValues(alpha: .25), spreadRadius: 6),
            const BoxShadow(color: Color(0x554A1A12), blurRadius: 14, offset: Offset(0, 6)),
          ],
        ),
        alignment: Alignment.center,
        child: Container(
          width: size * .36,
          height: size * .36,
          decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        ),
      );
}

class OsmAttribution extends StatelessWidget {
  const OsmAttribution({super.key});
  @override
  // Posisi diatur pemanggil (Align), supaya tidak selalu menempel di kiri atas.
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.all(6),
        child: DecoratedBox(
          decoration: BoxDecoration(color: Color(0xCCFFFFFF), borderRadius: BorderRadius.all(Radius.circular(6))),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Text('© OpenStreetMap', style: TextStyle(fontSize: 11, color: C.teks)),
          ),
        ),
      );
}
