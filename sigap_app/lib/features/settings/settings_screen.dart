import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app.dart';
import '../../app_controller.dart';
import '../../core/config.dart';
import '../../core/foto.dart';
import '../../core/theme.dart';
import '../../domain/risk_engine.dart';
import '../../widgets/common.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsState();
}

class _SettingsState extends ConsumerState<SettingsScreen> {
  int _taps = 0;
  String? _simCode;

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  /// Mode simulasi terbuka dengan mengetuk versi aplikasi 7 kali.
  Future<void> _tapVersion(AppController app) async {
    if (app.simUnlocked) return;
    setState(() => _taps++);
    if (_taps >= 7) {
      _taps = 0;
      await app.unlockSim();
      _snack('Mode simulasi terbuka');
    } else if (_taps >= 3) {
      _snack('${7 - _taps} ketukan lagi');
    }
  }

  Future<void> _editPenyuluh(AppController app) async {
    final c = TextEditingController(text: app.penyuluh);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nomor penyuluh'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.phone,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
          style: const TextStyle(fontSize: 20),
          decoration: const InputDecoration(hintText: '08xx xxxx xxxx'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (v != null) await app.setPenyuluh(v);
  }

  void _language() => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Bahasa'),
          content: const Column(mainAxisSize: MainAxisSize.min, children: [
            RadioListTile<int>(value: 0, groupValue: 0, onChanged: null, title: Text('Bahasa Indonesia')),
          ]),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final vols = app.simVolcanoes;
        _simCode ??= vols.isEmpty ? null : vols.first.$1;
        if (_simCode != null && !vols.any((v) => v.$1 == _simCode)) _simCode = vols.isEmpty ? null : vols.first.$1;
        final simLevel = _simCode == null ? null : app.sim[_simCode];
        return Scaffold(
          appBar: AppBar(toolbarHeight: app.simActive ? 76 : 64, title: const Text('Pengaturan')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              _group([
                _row('Bahasa', 'Bahasa Indonesia', trailing: const Icon(Icons.chevron_right_rounded), onTap: _language),
                _row('Huruf besar', 'Lebih mudah dibaca',
                    trailing: Switch(value: app.bigText, onChanged: app.setBigText, activeTrackColor: C.bata)),
                _row('Notifikasi status', 'Kabar saat bahaya naik',
                    trailing: Switch(value: app.notifOn, onChanged: app.setNotifOn, activeTrackColor: C.bata)),
                _row('Nomor penyuluh', app.penyuluh.isEmpty ? 'Belum diisi' : app.penyuluh,
                    trailing: const Icon(Icons.edit_rounded, color: C.bata), onTap: () => _editPenyuluh(app)),
              ]),
              if (app.simUnlocked) ...[
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBE3D4),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: C.jingga, width: 1.5),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Mode simulasi',
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Color(0xFF9A4510))),
                    const SizedBox(height: 4),
                    const Text('Untuk demo. Data asli tidak berubah.',
                        style: TextStyle(fontSize: 15)),
                    const SizedBox(height: 14),
                    const Text('Gunung', style: TextStyle(fontSize: 15, color: C.redup)),
                    const SizedBox(height: 6),
                    if (vols.isEmpty)
                      const Text('Tambah kandang dulu.', style: TextStyle(fontSize: 16))
                    else
                      DropdownButtonFormField<String>(
                        value: _simCode,
                        items: [for (final v in vols) DropdownMenuItem(value: v.$1, child: Text(v.$2))],
                        onChanged: (v) => setState(() => _simCode = v),
                      ),
                    const SizedBox(height: 14),
                    const Text('Level', style: TextStyle(fontSize: 15, color: C.redup)),
                    const SizedBox(height: 6),
                    Row(children: [
                      for (final l in [1, 2, 3, 4])
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(right: l < 4 ? 8 : 0),
                            child: OutlinedButton(
                              onPressed: _simCode == null ? null : () => app.setSim(_simCode!, l),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                backgroundColor: simLevel == l ? levelColor(l) : Colors.white,
                                foregroundColor: simLevel == l ? Colors.white : levelColor(l),
                                side: BorderSide(color: levelColor(l), width: 1.5),
                                padding: EdgeInsets.zero,
                              ),
                              child: Text(levelRoman[l]!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ),
                    ]),
                    if (app.simActive) ...[
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: app.clearSim,
                        style: OutlinedButton.styleFrom(foregroundColor: C.jingga, side: const BorderSide(color: C.jingga, width: 1.5)),
                        child: const Text('Matikan Simulasi'),
                      ),
                    ],
                  ]),
                ),
              ],
              const SizedBox(height: 18),
              _group([
                _row('Contoh notifikasi', 'Kirim notifikasi uji ke HP ini',
                    trailing: const Icon(Icons.notifications_active_rounded, color: C.bata), onTap: () async {
                  if (app.kandang.isEmpty) return _snack('Tambah kandang dulu');
                  if (app.notifGranted != true) {
                    await app.setNotifOn(true);
                    if (app.notifGranted != true) return _snack('Izin notifikasi belum diberikan');
                  }
                  await app.testNotification();
                }),
                _row('Contoh notifikasi gerakan tanah', 'Laporan longsor di dekat kandang',
                    trailing: const Icon(Icons.landslide_rounded, color: C.bata), onTap: () async {
                  if (app.kandang.isEmpty) return _snack('Tambah kandang dulu');
                  if (app.notifGranted != true) {
                    await app.setNotifOn(true);
                    if (app.notifGranted != true) return _snack('Izin notifikasi belum diberikan');
                  }
                  await app.testGroundNotification();
                }),
                _row('Contoh notifikasi abu', 'Membuka Tanya SIGAP: cek pakan dan air',
                    trailing: const Icon(Icons.forum_rounded, color: C.bata), onTap: () async {
                  if (app.kandang.isEmpty) return _snack('Tambah kandang dulu');
                  if (app.notifGranted != true) {
                    await app.setNotifOn(true);
                    if (app.notifGranted != true) return _snack('Izin notifikasi belum diberikan');
                  }
                  await app.testAshNotification();
                }),
                _row('Kredit foto', 'Foto gunung dari Wikimedia Commons',
                    trailing: const Icon(Icons.photo_rounded, color: C.bata), onTap: () => _kreditFoto(context)),
                _row('Lisensi', 'Komponen yang dipakai',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showLicensePage(context: context, applicationName: 'SIGAP', applicationVersion: Config.appVersion)),
                _row('Tentang SIGAP',
                    'Versi ${Config.appVersion}${app.simUnlocked ? '' : _taps > 0 ? ' ($_taps/7)' : ''}',
                    trailing: const Icon(Icons.info_outline_rounded), onTap: () => _tapVersion(app)),
              ]),
              const SizedBox(height: 16),
              const Text('Data: MAGMA Indonesia, PVMBG.\n$disclaimer',
                  style: TextStyle(fontSize: 13, color: C.redup, height: 1.5)),
            ],
          ),
        );
      },
    );
  }

  void _kreditFoto(BuildContext context) => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Kredit foto'),
          scrollable: true,
          content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Dari Wikimedia Commons, sudah dipotong.',
                style: TextStyle(fontSize: 15, color: C.redup)),
            for (final (judul, pembuat, lisensi) in kreditFoto)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('$judul\n$pembuat · $lisensi', style: const TextStyle(fontSize: 14)),
              ),
          ]),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))],
        ),
      );

  Widget _group(List<Widget> rows) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: C.garis),
            rows[i],
          ],
        ]),
      );

  Widget _row(String title, String sub, {Widget? trailing, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                Text(sub, style: const TextStyle(fontSize: 14, color: C.redup)),
              ]),
            ),
            if (trailing != null) trailing,
          ]),
        ),
      );
}
