import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';
import '../domain/checklist.dart' show decisionText;
import '../domain/risk_engine.dart';

/// "2026-12-13" -> "13 Des".
String fmtTanggal(String iso) {
  final t = DateTime.tryParse(iso);
  return t == null ? iso : DateFormat('d MMM', 'id_ID').format(t);
}

String fmtKm(double v) => NumberFormat('#,##0.#', 'id_ID').format(v);

/// Jam WIB untuk label "Diperbarui".
String fmtWib(DateTime t) {
  final w = t.toUtc().add(const Duration(hours: 7));
  final now = DateTime.now().toUtc().add(const Duration(hours: 7));
  final jam = DateFormat('HH.mm').format(w);
  final sameDay = w.year == now.year && w.month == now.month && w.day == now.day;
  return sameDay ? '$jam WIB' : '${DateFormat('d MMM', 'id_ID').format(w)}, $jam WIB';
}

/// Ikon per keputusan, supaya arti terbaca tanpa harus membaca warna.
IconData decisionIcon(Decision d) => switch (d) {
      Decision.aman => Icons.check_circle_rounded,
      Decision.bersiap => Icons.inventory_2_rounded,
      Decision.pindahkan => Icons.local_shipping_rounded,
      Decision.tinggalkan => Icons.directions_run_rounded,
    };

/// Kalimat perintah singkat per keputusan (untuk judul besar).
String decisionHeadline(Decision d) => switch (d) {
      Decision.aman => 'Aman, tetap pantau',
      Decision.bersiap => 'Bersiap evakuasi',
      Decision.pindahkan => 'Pindahkan ternak hari ini',
      Decision.tinggalkan => 'Tinggalkan area sekarang',
    };

/// Kalimat pendukung di bawah judul keputusan (tidak mengulang judul).
String decisionReason(Decision d) => switch (d) {
      Decision.aman => 'Tidak ada tindakan mendesak saat ini.',
      Decision.bersiap => 'Siapkan ternak dan perlengkapan evakuasi.',
      Decision.pindahkan => 'Bawa ke penampungan di luar zona bahaya.',
      Decision.tinggalkan => 'Jangan kembali ke kandang.',
    };

class DecisionPill extends StatelessWidget {
  final Decision d;
  const DecisionPill(this.d, {super.key});
  @override
  Widget build(BuildContext context) {
    final (bg, fg, _) = decisionColors(d);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 14, 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(decisionIcon(d), size: 16, color: fg),
        const SizedBox(width: 6),
        Text(d.label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
      ]),
    );
  }
}

/// Judul bagian dengan nomor langkah, supaya urutan baca jelas.
class SectionTitle extends StatelessWidget {
  final String text;
  final String? trailing;
  final int? step;
  const SectionTitle(this.text, {super.key, this.trailing, this.step});
  @override
  // Keterangan di bawah judul, bukan di kanan: dengan huruf besar keduanya sempat bertabrakan.
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (step != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: CircleAvatar(
              radius: 13,
              backgroundColor: C.bata,
              child: Text('$step', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white)),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, height: 1.3)),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(trailing!, style: const TextStyle(fontSize: 15, color: C.redup)),
              ),
          ]),
        ),
      ]);
}

/// Lembar penjelasan arti Level gunung dan keputusan kandang.
void showLevelGuide(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.krem,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (c) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * .85),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 20),
          children: [
            Center(
              child: Container(
                  width: 44, height: 5, decoration: BoxDecoration(color: C.garis, borderRadius: BorderRadius.circular(3))),
            ),
            const SizedBox(height: 16),
            const Text('Level gunung', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Ditetapkan PVMBG. Makin tinggi, makin berbahaya.', style: TextStyle(fontSize: 15, color: C.redup)),
            const SizedBox(height: 12),
            for (final l in const [1, 2, 3, 4])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Container(
                    width: 64,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(color: levelColor(l), borderRadius: BorderRadius.circular(10)),
                    alignment: Alignment.center,
                    child: Text('Level ${levelRoman[l]}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
                  const SizedBox(width: 12),
                  Text(levelNames[l]!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ]),
              ),
            const SizedBox(height: 16),
            const Text('Keputusan untuk kandangmu', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Dilihat dari level gunung dan jarak kandang.',
                style: TextStyle(fontSize: 15, color: C.redup)),
            const SizedBox(height: 12),
            for (final d in Decision.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Builder(builder: (_) {
                  final (bg, fg, ic) = decisionColors(d);
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Icon(decisionIcon(d), color: ic, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(d.label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg)),
                          const SizedBox(height: 2),
                          Text(decisionText[d.label]!, style: const TextStyle(fontSize: 15)),
                        ]),
                      ),
                    ]),
                  );
                }),
              ),
            const SizedBox(height: 6),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Mengerti')),
          ],
        ),
      ),
    ),
  );
}

class LevelChip extends StatelessWidget {
  final int level;
  const LevelChip(this.level, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: levelColor(level), borderRadius: BorderRadius.circular(99)),
        child: Text('Level ${levelRoman[level]} · ${levelNames[level]}',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
      );
}

class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color = Colors.white});
  @override
  Widget build(BuildContext context) => Material(
        color: color,
        borderRadius: BorderRadius.circular(20),
        elevation: 0,
        shadowColor: const Color(0x12591F14),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0x10591F14), blurRadius: 24, offset: Offset(0, 8))],
            ),
            child: child,
          ),
        ),
      );
}

/// Ikon gunung sederhana (segitiga) seperti di desain.
class MountainIcon extends StatelessWidget {
  final double size;
  final Color bg;
  final Color fg;
  const MountainIcon({super.key, this.size = 48, this.bg = C.pucat, this.fg = C.bata});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
        alignment: Alignment.center,
        child: ClipPath(
          clipper: TriangleClipper(),
          child: Container(width: size * .58, height: size * .46, color: fg),
        ),
      );
}

class TriangleClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) => Path()
    ..moveTo(s.width / 2, 0)
    ..lineTo(s.width, s.height)
    ..lineTo(0, s.height)
    ..close();
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

const disclaimer =
    'SIGAP bukan peringatan resmi. Ikuti arahan PVMBG dan BPBD.';

Future<void> callNumber(BuildContext context, String number) async {
  final n = number.replaceAll(RegExp(r'[^\d+]'), '');
  if (n.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nomor penyuluh belum diisi. Isi di Pengaturan.')));
    return;
  }
  await launchUrl(Uri(scheme: 'tel', path: n));
}
