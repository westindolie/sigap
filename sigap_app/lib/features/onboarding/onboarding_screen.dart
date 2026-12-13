import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/foto.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// 3 slide: penjelasan, empat keputusan, izin lokasi + notifikasi.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  final _pc = PageController();
  int _page = 0;
  bool _busy = false;

  void _next() => _pc.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
  void _skip() => _pc.animateToPage(2, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);

  Future<void> _allow() async {
    setState(() => _busy = true);
    final app = ref.read(appProvider);
    await app.requestPermissions();
    if (!mounted) return;
    setState(() => _busy = false);
    final off = <String>[
      if (app.locationGranted != true)
        'Tanpa lokasi: peringatan "Jangan Naik" mati. Titik kandang tetap bisa dipilih di peta.',
      if (app.notifGranted != true)
        'Tanpa notifikasi: status hanya terlihat di dalam aplikasi.',
    ];
    if (off.isNotEmpty) await _explain(off);
    await _finish();
  }

  Future<void> _later() async {
    await _explain(const [
      'Tanpa lokasi: peringatan "Jangan Naik" mati.',
      'Tanpa notifikasi: status hanya terlihat di dalam aplikasi.',
    ]);
    await _finish();
  }

  Future<void> _explain(List<String> items) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Beberapa fitur tidak aktif'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final i in items) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(i)),
              const Text('Bisa dinyalakan nanti di pengaturan HP.', style: TextStyle(color: C.redup)),
            ],
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti'))],
        ),
      );

  Future<void> _finish() async {
    final app = ref.read(appProvider);
    await app.finishOnboarding();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/home');
    if (app.kandang.isEmpty) Navigator.of(context).pushNamed('/add');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          SizedBox(
            height: 52,
            child: _page < 2
                ? Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: TextButton(
                        onPressed: _skip,
                        style: TextButton.styleFrom(backgroundColor: C.pucat, foregroundColor: C.bata),
                        child: const Text('Lewati', style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  )
                : null,
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                const _Slide(
                  art: _Art1(),
                  title: 'Pantau gunung dari kandangmu',
                  body: 'Lihat apakah kandangmu dekat gunung api dan masuk daerah bahaya.',
                ),
                const _Slide(
                  art: _Art2(),
                  title: 'Tahu kapan ternak harus dipindahkan',
                  body: 'Status gunung jadi satu perintah yang jelas.',
                ),
                _Permissions(busy: _busy, onAllow: _allow, onLater: _later),
              ],
            ),
          ),
          if (_page < 2)
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 28),
              child: Column(children: [
                _Dots(_page),
                const SizedBox(height: 24),
                FilledButton(onPressed: _next, child: Text(_page == 0 ? 'Lanjut' : 'Mulai')),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  final int page;
  const _Dots(this.page);
  @override
  Widget build(BuildContext context) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 3; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == page ? 28 : 8,
              height: 8,
              decoration: BoxDecoration(
                  color: i == page ? C.bata : C.pucat, borderRadius: BorderRadius.circular(4)),
            ),
        ],
      );
}

class _Slide extends StatelessWidget {
  final Widget art;
  final String title;
  final String body;
  const _Slide({required this.art, required this.title, required this.body});
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          const SizedBox(height: 16),
          Center(child: art),
          const SizedBox(height: 36),
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 14),
          Text(body, style: const TextStyle(fontSize: 18, color: C.redup, height: 1.5)),
        ],
      );
}

class _Art1 extends StatelessWidget {
  const _Art1();
  @override
  Widget build(BuildContext context) => ClipOval(
        child: Image.asset(fotoOnboarding,
            width: 260, height: 260, fit: BoxFit.cover, semanticLabel: 'Sawah dengan Gunung Merapi di kejauhan'),
      );
}

class _Art2 extends StatelessWidget {
  const _Art2();
  @override
  Widget build(BuildContext context) {
    const rows = [
      ('AMAN', 'Normal', C.hijau),
      ('BERSIAP', 'Waspada', C.kuning),
      ('PINDAHKAN', 'Siaga', C.jingga),
      ('TINGGALKAN', 'Awas', C.merah),
    ];
    return Container(
      width: 260,
      height: 260,
      decoration: const BoxDecoration(color: C.pucat, shape: BoxShape.circle),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (final (d, l, c) in rows)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Container(width: 16, height: 16, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Expanded(child: Text(d, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
              Text(l, style: const TextStyle(fontSize: 13, color: C.redup)),
            ]),
          ),
      ]),
    );
  }
}

class _Permissions extends StatelessWidget {
  final bool busy;
  final VoidCallback onAllow;
  final VoidCallback onLater;
  const _Permissions({required this.busy, required this.onAllow, required this.onLater});

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          const SizedBox(height: 8),
          const Text('IZIN APLIKASI',
              style: TextStyle(fontSize: 14, letterSpacing: 1.5, color: C.bata, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text('Satu langkah lagi', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const SizedBox(height: 24),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Column(children: const [
              _PermRow(icon: Icons.location_on_rounded, title: 'Lokasi', body: 'Untuk menandai kandang'),
              Divider(color: C.garis, height: 1),
              _PermRow(icon: Icons.notifications_rounded, title: 'Notifikasi', body: 'Kabar saat bahaya naik'),
              SizedBox(height: 4),
            ]),
          ),
          const SizedBox(height: 14),
          const Text('Data kandang disimpan di HP-mu. Hanya titik lokasinya dikirim untuk cek bahaya.',
              style: TextStyle(fontSize: 15, color: C.redup, height: 1.45)),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: busy ? null : onAllow,
            child: busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Izinkan dan Lanjut'),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: busy ? null : onLater,
            child: const Text('Nanti saja', style: TextStyle(fontSize: 16, color: C.redup)),
          ),
          const SizedBox(height: 24),
        ],
      );
}

class _PermRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _PermRow({required this.icon, required this.title, required this.body});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: C.pucat, shape: BoxShape.circle),
            child: Icon(icon, color: C.bata, size: 26),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(body, style: const TextStyle(fontSize: 15, color: C.redup)),
            ]),
          ),
        ]),
      );
}
