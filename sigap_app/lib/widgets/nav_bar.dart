import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app.dart';
import '../core/theme.dart';

enum NavTab { home, tanya, map, riwayat }

/// Navigasi bawah: Beranda, Tanya AI, Tambah kandang (tengah), Peta, Riwayat cek.
/// Pengaturan ada di pojok kanan atas Beranda.
class SigapNavBar extends ConsumerWidget {
  final NavTab current;
  const SigapNavBar({super.key, required this.current});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    void go(NavTab t) {
      if (t == current) return;
      final nav = Navigator.of(context);
      // Dari tab selain Beranda: ganti layar, jangan menumpuk. Tombol kembali tetap ke Beranda.
      void open(String route, [Object? arg]) => current == NavTab.home
          ? nav.pushNamed(route, arguments: arg)
          : nav.pushReplacementNamed(route, arguments: arg);
      switch (t) {
        case NavTab.home:
          nav.pushNamedAndRemoveUntil('/home', (_) => false);
        case NavTab.tanya:
          open('/tanya');
        case NavTab.riwayat:
          open('/tanya-riwayat');
        case NavTab.map:
          final k = app.worst;
          if (k == null) {
            nav.pushNamed('/add');
          } else {
            open('/map', k.id);
          }
      }
    }

    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        height: 70,
        decoration: BoxDecoration(color: C.coklat, borderRadius: BorderRadius.circular(35)),
        child: Row(children: [
          _item(Icons.home_rounded, 'Beranda', current == NavTab.home, () => go(NavTab.home)),
          _item(Icons.forum_rounded, 'Tanya AI', current == NavTab.tanya, () => go(NavTab.tanya)),
          Expanded(
            child: Center(
              child: Material(
                color: C.bata,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.of(context).pushNamed('/add'),
                  child: const SizedBox(
                    width: 58,
                    height: 58,
                    child: Icon(Icons.add_rounded, color: Colors.white, size: 32, semanticLabel: 'Tambah kandang'),
                  ),
                ),
              ),
            ),
          ),
          _item(Icons.map_rounded, 'Peta', current == NavTab.map, () => go(NavTab.map)),
          _item(Icons.history_rounded, 'Riwayat', current == NavTab.riwayat, () => go(NavTab.riwayat)),
        ]),
      ),
    );
  }

  Widget _item(IconData i, String label, bool on, VoidCallback f) => Expanded(
        child: InkWell(
          onTap: f,
          borderRadius: BorderRadius.circular(30),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(i, color: on ? Colors.white : const Color(0xFFE3B9AC), size: 24),
            const SizedBox(height: 2),
            // Huruf besar: label dikecilkan agar tidak menyentuh tepi bilah.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label,
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 12,
                        color: on ? Colors.white : const Color(0xFFE3B9AC),
                        fontWeight: on ? FontWeight.w600 : FontWeight.w400)),
              ),
            ),
          ]),
        ),
      );
}
