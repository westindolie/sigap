import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/models/geo_extras.dart';
import '../../widgets/common.dart';
import '../../widgets/geo_cards.dart';

/// Layar baru: foto kamera layar penuh, bisa diperbesar, dengan pilihan kamera.
class CameraScreen extends StatefulWidget {
  final CameraArgs args;
  const CameraScreen({super.key, required this.args});
  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  late int _i = widget.args.index;

  @override
  Widget build(BuildContext context) {
    final frames = widget.args.frames;
    final f = frames[_i];
    final stale = f.isStale();
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('Puncak ${widget.args.volcanoName}', style: const TextStyle(color: Colors.white)),
      ),
      body: Column(children: [
        Expanded(
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Opacity(opacity: stale ? 0.55 : 1, child: CameraImage(geo: widget.args.geo, frame: f, fit: BoxFit.contain)),
            ),
          ),
        ),
        Container(
          width: double.infinity,
          color: C.coklat,
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: SafeArea(
            top: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${f.sensorLabel}${f.station != null ? ' · stasiun ${f.station}' : ''}',
                  style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(
                '${agoText(f.capturedAt)}${f.capturedAt != null ? ' (${fmtWib(f.capturedAt!)})' : ''}',
                style: TextStyle(color: stale ? const Color(0xFFFFB4A8) : C.pucat, fontSize: 15),
              ),
              if (stale)
                const Text('Kamera mungkin bermasalah', style: TextStyle(color: Color(0xFFFFB4A8), fontSize: 15)),
              if (f.isThermal)
                const Text('Warna terang = suhu lebih tinggi', style: TextStyle(color: C.pucat, fontSize: 14)),
              const SizedBox(height: 4),
              const Text('Cubit untuk memperbesar.', style: TextStyle(color: C.pucat, fontSize: 13)),
              if (frames.length > 1) ...[
                const SizedBox(height: 10),
                SizedBox(
                  height: 44,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: frames.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (c, i) => ChoiceChip(
                      label: Text('${i + 1}. ${frames[i].sensor}'),
                      selected: i == _i,
                      onSelected: (_) => setState(() => _i = i),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}
