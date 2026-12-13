import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme.dart';

/// Nomor pengaduan dan darurat untuk evakuasi dan kesehatan ternak.
/// Nomor tetap (tidak diisi manual oleh peternak).
class Kontak {
  final String nama;
  final String nomor;
  final String guna;
  final bool telepon;
  final bool whatsapp;
  const Kontak(this.nama, this.nomor, this.guna, {this.telepon = true, this.whatsapp = false});
}

const kontak112 = Kontak('Layanan Darurat 112', '112',
    'Bebas pulsa, 24 jam. Terhubung ke tim penyelamat daerah (Damkar, BPBD, Satpol PP) untuk evakuasi darurat.');

/// Crisis Center Ditjen PKH (Kementan): ternak sakit mendadak atau wabah.
const kontakPkh = Kontak('Crisis Center Ditjen PKH', '081111827889',
    'Ternak sakit mendadak atau wabah (misalnya PMK, Antraks). Telepon atau WhatsApp.',
    whatsapp: true);

const kontakDarurat = <Kontak>[
  kontak112,
  Kontak('Pemadam Kebakaran (Damkar)', '113',
      'Evakuasi fisik ternak besar (sapi, kerbau, kambing) yang terperosok atau terjebak.'),
  Kontak('Basarnas', '115', 'Evakuasi ternak saat bencana besar.'),
  Kontak('BNPB', '117', 'Bencana alam skala besar, misalnya banjir bandang atau tanah longsor.'),
  kontakPkh,
  Kontak('Layanan Informasi Ditjen PKH', '081322224125', 'Tanya kesehatan ternak lewat chat WhatsApp.',
      telepon: false, whatsapp: true),
];

String tampilNomor(String n) {
  if (n.length < 8) return n;
  final p = <String>[];
  for (var i = 0; i < n.length; i += 4) {
    p.add(n.substring(i, i + 4 > n.length ? n.length : i + 4));
  }
  return p.join('-');
}

Future<void> telepon(String nomor) => launchUrl(Uri(scheme: 'tel', path: nomor));

Future<void> whatsapp(String nomor) {
  final w = nomor.startsWith('0') ? '62${nomor.substring(1)}' : nomor;
  return launchUrl(Uri.parse('https://wa.me/$w'), mode: LaunchMode.externalApplication);
}

/// Lembar daftar nomor darurat. [utama] ditaruh paling atas.
Future<void> showKontak(BuildContext context, {Kontak? utama}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) {
        final list = [if (utama != null) utama, ...kontakDarurat.where((k) => k != utama)];
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: .75,
          maxChildSize: .95,
          builder: (c, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
            const Text('Kontak darurat', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            const Text('Nomor pengaduan untuk evakuasi dan kesehatan ternak.',
                style: TextStyle(fontSize: 15, color: C.redup)),
            const SizedBox(height: 12),
            for (final k in list) KontakTile(k),
          ]),
        );
      },
    );

class KontakTile extends StatelessWidget {
  final Kontak k;
  const KontakTile(this.k, {super.key});

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(k.nama, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
              Text(tampilNomor(k.nomor), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: C.bata)),
            ]),
            const SizedBox(height: 4),
            Text(k.guna, style: const TextStyle(fontSize: 15, color: C.redup, height: 1.35)),
            const SizedBox(height: 10),
            Row(children: [
              if (k.telepon)
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => telepon(k.nomor),
                    icon: const Icon(Icons.call_rounded),
                    label: const Text('Telepon'),
                  ),
                ),
              if (k.telepon && k.whatsapp) const SizedBox(width: 10),
              if (k.whatsapp)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => whatsapp(k.nomor),
                    icon: const Icon(Icons.chat_rounded),
                    label: const Text('WhatsApp'),
                  ),
                ),
            ]),
          ]),
        ),
      );
}
