import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../core/foto.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});
  @override
  ConsumerState<SplashScreen> createState() => _SplashState();
}

class _SplashState extends ConsumerState<SplashScreen> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 1200), () {
      final app = ref.read(appProvider);
      if (!mounted) return;
      if (app.onboarded) {
        Navigator.of(context).pushReplacementNamed('/home');
        if (app.kandang.isNotEmpty) app.refresh();
        // Aplikasi dibuka dari notifikasi (abu, pengingat, status): buka layar tujuannya.
        WidgetsBinding.instance.addPostFrameCallback((_) => app.consumeLaunchPayload());
      } else {
        Navigator.of(context).pushReplacementNamed('/onboarding');
      }
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bata,
      body: Stack(children: [
        Positioned.fill(child: Image.asset(fotoSplash, fit: BoxFit.cover)),
        // Lapisan bata agar nama dan keterangan tetap terbaca di atas foto.
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x999E3B2B), Color(0xCC6B2419), Color(0xE64A1A12)],
              ),
            ),
          ),
        ),
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Stack(alignment: Alignment.center, children: [
              _circle(120, const Color(0x1FFFFFFF)),
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: MountainIcon(size: 90, bg: Colors.transparent, fg: C.coklat),
              ),
            ]),
            const SizedBox(height: 18),
            const Text('SIGAP',
                style: TextStyle(fontSize: 46, fontWeight: FontWeight.w700, letterSpacing: 2, color: Colors.white)),
            const SizedBox(height: 6),
            const Text('Sistem Informasi Gunung Api untuk Peternak',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: C.pucat)),
          ]),
        ),
        const Positioned(
          left: 0,
          right: 0,
          bottom: 48,
          child: Text('Data resmi PVMBG · MAGMA Indonesia',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: C.pucat)),
        ),
      ]),
    );
  }

  Widget _circle(double s, Color c) =>
      Container(width: s, height: s, decoration: BoxDecoration(color: c, shape: BoxShape.circle));
}
