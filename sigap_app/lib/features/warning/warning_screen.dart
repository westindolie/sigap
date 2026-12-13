import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../core/geo.dart';
import '../../core/theme.dart';
import '../../domain/risk_engine.dart';
import '../../widgets/common.dart';

/// Layar merah penuh "Jangan Naik" dengan getaran dan tombol "Saya menjauh".
class WarningScreen extends AppView {
  final int kandangId;
  const WarningScreen({super.key, required this.kandangId});

  @override
  Widget buildView(BuildContext context, AppController app) {
    final k = app.byId(kandangId);
    final r = app.result(kandangId);
    final p = app.location.last;
    final dk = (p != null && k != null)
        ? haversineKm(p.latitude, p.longitude, k.lat, k.lng)
        : null;
    final awas = r?.decision == Decision.tinggalkan;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: C.merahTua,
        body: Stack(
          children: [
            Positioned(
              left: -120,
              top: -80,
              child: _c(420, const Color(0xFFA3241A)),
            ),
            Positioned(
              right: -200,
              bottom: -160,
              child: _c(400, const Color(0xFF701510)),
            ),
            SafeArea(
              // Bisa digulir bila layar pendek; tombol tetap di dasar bila ruang cukup.
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                        child: Column(
                          children: [
                            const _Pulse(),
                            const SizedBox(height: 24),
                            const Text(
                              'JANGAN NAIK',
                              style: TextStyle(
                                fontSize: 38,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${awas ? 'Status AWAS' : 'Status ${levelNames[r?.level] ?? ''}'}. '
                              '${k?.nama ?? 'Kandang'} ada di zona bahaya, dan kamu sedang mendekat.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 18,
                                color: Color(0xFFF8D7D3),
                                height: 1.4,
                              ),
                            ),
                            const SizedBox(height: 24),
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: const Color(0x1FFFFFFF),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: IntrinsicHeight(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: _stat(
                                        'Jarak ke kandang',
                                        dk == null ? '-' : '${fmtKm(dk)} km',
                                      ),
                                    ),
                                    const VerticalDivider(
                                      color: Color(0x4DFFFFFF),
                                      width: 24,
                                    ),
                                    Expanded(
                                      child: _stat(
                                        'Kandang ke puncak',
                                        r == null
                                            ? '-'
                                            : '${fmtKm(r.distanceKm)} km',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            const Text(
                              'Ternak bisa dicari lagi. Nyawamu tidak.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            const Spacer(),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: C.merahTua,
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Saya Menjauh'),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                              onPressed: () =>
                                  callNumber(context, app.penyuluh),
                              child: const Text('Hubungi Penyuluh'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _c(double s, Color c) => Container(
    width: s,
    height: s,
    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
  );

  Widget _stat(String l, String v) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(l, style: const TextStyle(fontSize: 14, color: Color(0xFFF8D7D3))),
      const SizedBox(height: 6),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          v,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    ],
  );
}

/// Segitiga peringatan berdenyut + getar beberapa kali.
class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _a = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);
  Timer? _t;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    HapticFeedback.vibrate();
    _t = Timer.periodic(const Duration(milliseconds: 700), (t) {
      HapticFeedback.vibrate();
      if (++_n >= 5) t.cancel();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _a,
    builder: (c, _) => Container(
      width: 160,
      height: 160,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.lerp(
          const Color(0x26FFFFFF),
          const Color(0x40FFFFFF),
          _a.value,
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 120 + 8 * _a.value,
        height: 120 + 8 * _a.value,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0x40FFFFFF),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.warning_rounded, color: Colors.white, size: 84),
      ),
    ),
  );
}
