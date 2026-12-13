import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../data/models/geo_extras.dart';
import '../../widgets/common.dart';

/// Layar baru: Detail Laporan Gerakan Tanah (judul, lokasi, tanggal, deskripsi,
/// foto kejadian, rekomendasi resmi).
class GroundScreen extends AppView {
  final NearGround n;
  const GroundScreen({super.key, required this.n});

  @override
  Widget buildView(BuildContext context, AppController app) => _Body(app: app, n: n);
}

class _Body extends StatefulWidget {
  final AppController app;
  final NearGround n;
  const _Body({required this.app, required this.n});
  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  Future<GroundDetail?>? _f;

  @override
  void initState() {
    super.initState();
    _f = widget.app.geo?.groundDetail(widget.n.report.id);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.n.report;
    final k = widget.app.byId(widget.n.kandangId);
    return Scaffold(
      appBar: AppBar(toolbarHeight: widget.app.simActive ? 76 : 64, title: const Text('Laporan gerakan tanah')),
      body: FutureBuilder<GroundDetail?>(
        future: _f,
        builder: (c, s) {
          final d = s.data;
          final loading = s.connectionState != ConnectionState.done;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Text(d?.title ?? g.title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.3)),
              const SizedBox(height: 8),
              Text(
                [
                  'Kec. ${g.place}',
                  if (g.regency != null) titleCase(g.regency!),
                  if (g.province != null) titleCase(g.province!),
                ].join(', '),
                style: const TextStyle(fontSize: 16, color: C.redup),
              ),
              Text(
                '${g.time != null ? fmtWib(g.time!) : '-'} · ${fmtKm(widget.n.distanceKm)} km dari ${k?.nama ?? 'kandang'}',
                style: const TextStyle(fontSize: 16, color: C.redup),
              ),
              const SizedBox(height: 16),
              _Section(
                title: 'Rekomendasi resmi PVMBG',
                child: loading
                    ? const LinearProgressIndicator(color: C.bata, backgroundColor: C.pucat)
                    : d == null
                        ? const Text('Detail laporan belum bisa diambil. Periksa internet lalu buka lagi.',
                            style: TextStyle(fontSize: 16))
                        : d.recommendation.isEmpty
                            ? const Text('Rekomendasi masih dievaluasi tim PVMBG',
                                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600))
                            : _Paras(d.recommendation),
              ),
              if (d != null && d.photos.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Foto kejadian', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: d.photos.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (c, i) => ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: AspectRatio(
                        aspectRatio: 4 / 3,
                        child: Image.network(
                          d.photos[i],
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const ColoredBox(
                            color: C.pucat,
                            child: Center(child: Icon(Icons.broken_image_rounded, color: C.redup)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (d != null && d.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                _Section(title: 'Deskripsi', child: _Paras(d.description)),
              ],
              if (d?.reporter != null) ...[
                const SizedBox(height: 10),
                Text('Pelapor: ${d!.reporter}', style: const TextStyle(fontSize: 14, color: C.redup)),
              ],
              if ((d?.url ?? g.url) != null)
                TextButton(
                  onPressed: () => launchUrl(Uri.parse((d?.url ?? g.url)!), mode: LaunchMode.externalApplication),
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                  child: const Text('Buka laporan lengkap di MAGMA'),
                ),
              const SizedBox(height: 8),
              const Text('Data: MAGMA Indonesia, PVMBG. Laporan ini tidak mengubah status gunung.',
                  style: TextStyle(fontSize: 13, color: C.redup)),
            ],
          );
        },
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});
  @override
  Widget build(BuildContext context) => SoftCard(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: C.bata)),
          const SizedBox(height: 8),
          child,
        ]),
      );
}

class _Paras extends StatelessWidget {
  final List<String> ps;
  const _Paras(this.ps);
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final p in ps)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(p, style: const TextStyle(fontSize: 16, height: 1.5)),
            ),
        ],
      );
}
