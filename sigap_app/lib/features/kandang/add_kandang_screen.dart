import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../app.dart';
import '../../core/theme.dart';
import '../../data/magma_repository.dart';
import '../../data/models/kandang.dart';
import '../../domain/risk_engine.dart';
import '../../widgets/common.dart';
import '../../widgets/geo_cards.dart';
import '../../widgets/map_bits.dart';

/// Tambah kandang: 1) titik di peta + nama, 2) jenis & jumlah ternak, 3) selesai.
class AddKandangScreen extends ConsumerStatefulWidget {
  const AddKandangScreen({super.key});
  @override
  ConsumerState<AddKandangScreen> createState() => _AddState();
}

class _AddState extends ConsumerState<AddKandangScreen> {
  int _step = 0;
  final _map = MapController();
  final _nama = TextEditingController();
  final _pny = TextEditingController();
  late LatLng _point;
  StatusLookup? _info;
  bool _busy = false;
  bool _locating = false;
  bool _saving = false;
  Timer? _deb;
  int _req = 0;
  final _count = {for (final k in jenisTernak.keys) k: 0};
  int? _savedId;

  @override
  void initState() {
    super.initState();
    final app = ref.read(appProvider);
    final last = app.kandang.isEmpty ? null : app.kandang.last;
    // Titik awal: kandang terakhir, atau lereng selatan Merapi (skenario demo PRD).
    _point = last == null ? const LatLng(-7.587, 110.442) : LatLng(last.lat, last.lng);
    _pny.text = app.penyuluh;
    _lookup();
  }

  @override
  void dispose() {
    _deb?.cancel();
    _nama.dispose();
    _pny.dispose();
    super.dispose();
  }

  void _moved(MapCamera cam) {
    _point = cam.center;
    _deb?.cancel();
    setState(() => _busy = true);
    _deb = Timer(const Duration(milliseconds: 600), _lookup);
  }

  Future<void> _lookup() async {
    final id = ++_req;
    setState(() => _busy = true);
    final r = await ref.read(appProvider).magma.lookup(_point.latitude, _point.longitude);
    if (!mounted || id != _req) return;
    setState(() {
      _info = r;
      _busy = false;
    });
  }

  Future<void> _myLocation() async {
    setState(() => _locating = true);
    final p = await ref.read(appProvider).location.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (p == null) {
      _snack('Lokasi tidak bisa dibaca. Nyalakan GPS, atau geser peta.');
      return;
    }
    _map.move(LatLng(p.latitude, p.longitude), 15);
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  void _toStep2() {
    if (_nama.text.trim().isEmpty) return _snack('Isi nama kandang dulu');
    if (_busy) return _snack('Tunggu, sedang mengecek titik kandang');
    if (_info?.status == null) return _snack(_info?.problem ?? 'Titik belum bisa dicek');
    FocusScope.of(context).unfocus();
    setState(() => _step = 1);
  }

  Future<void> _save() async {
    final ternak = [
      for (final e in _count.entries)
        if (e.value > 0) Ternak(e.key, e.value),
    ];
    if (ternak.isEmpty) return _snack('Isi minimal satu jenis ternak (jumlah lebih dari 0)');
    setState(() => _saving = true);
    final app = ref.read(appProvider);
    final id = await app.addKandang(
      nama: _nama.text,
      lat: _point.latitude,
      lng: _point.longitude,
      ternak: ternak,
      status: _info?.status,
      penyuluhBaru: _pny.text,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      _savedId = id;
      _step = 2;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_step == 2) return _Done(kandangId: _savedId!);
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step = 0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Column(children: [
            Text(_step == 0 ? 'Tambah Kandang' : 'Data Ternak'),
            Text('Langkah ${_step + 1} dari 2', style: const TextStyle(fontSize: 14, color: C.redup)),
          ]),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: _step == 0 ? .5 : 1,
                  minHeight: 6,
                  backgroundColor: C.pucat,
                  color: C.bata,
                ),
              ),
            ),
          ),
        ),
        body: _step == 0 ? _step1() : _step2(),
      ),
    );
  }

  Widget _step1() {
    final s = _info?.status;
    // Keyboard terbuka: bagian bawah boleh memakai seluruh tinggi, peta mengalah.
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    return LayoutBuilder(builder: (context, box) => Column(children: [
      Expanded(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Stack(children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _point,
                  initialZoom: 12,
                  onPositionChanged: (cam, _) => _moved(cam),
                ),
                children: [
                  osmTiles(),
                  if (s != null) dangerCircle(s),
                  if (s != null) MarkerLayer(markers: [volcanoMarker(s)]),
                  const Align(alignment: Alignment.topLeft, child: OsmAttribution()),
                ],
              ),
              const IgnorePointer(child: Center(child: CenterPin())),
              Positioned(
                left: 0,
                right: 0,
                bottom: 14,
                child: Center(
                  child: Material(
                    color: Colors.white,
                    shape: const StadiumBorder(),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: _locating ? null : _myLocation,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          _locating
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.my_location_rounded, color: C.bata, size: 20),
                          const SizedBox(width: 8),
                          const Text('Pakai lokasi saya', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
      // Bisa digulir supaya tombol Lanjut tetap terjangkau (huruf besar, keyboard terbuka).
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: keyboard ? box.maxHeight : box.maxHeight * .7),
        child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 16, 24, 16 + MediaQuery.of(context).padding.bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Geser peta sampai titik merah pas di kandang.',
              style: TextStyle(fontSize: 15, color: C.redup)),
          const SizedBox(height: 10),
          TextField(
            controller: _nama,
            textCapitalization: TextCapitalization.words,
            style: const TextStyle(fontSize: 18),
            decoration: const InputDecoration(labelText: 'Nama kandang', hintText: 'contoh: Kandang Lereng Timur'),
          ),
          const SizedBox(height: 12),
          _nearBox(),
          const SizedBox(height: 14),
          FilledButton(onPressed: _toStep2, child: const Text('Lanjut')),
        ]),
        ),
      ),
    ]));
  }

  Widget _nearBox() {
    final i = _info;
    Widget content;
    if (_busy && i?.status == null) {
      content = const Text('Mencari gunung terdekat...', style: TextStyle(fontSize: 17));
    } else if (i == null) {
      content = const Text('-');
    } else if (i.status == null) {
      content = Text(i.problem ?? 'Titik tidak bisa dicek', style: const TextStyle(fontSize: 16, color: C.merah));
    } else {
      final s = i.status!;
      final r = evaluate(0, s);
      final tag = s.inRadius == true
          ? 'Dalam radius'
          : s.inZone == true
              ? 'Dalam zona rawan'
              : 'Di luar radius';
      final danger = s.inRadius == true || s.inZone == true;
      content = Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Gunung terdekat', style: TextStyle(fontSize: 14, color: C.redup)),
            Text(s.volcanoName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            Text('${fmtKm(s.distanceKm)} km · Level ${levelRoman[r.level]} (${levelNames[r.level]})${i.offline ? ' · data cadangan' : ''}',
                style: const TextStyle(fontSize: 14, color: C.redup)),
            if (!s.fromFallback) ...[
              const SizedBox(height: 6),
              GeoTags(krbLevel: s.krbLevel, inZone: s.inZone, groundLevel: s.groundLevel),
            ],
          ]),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: danger ? const Color(0xFFF6D9C9) : const Color(0xFFDDEBD9),
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(tag,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: danger ? const Color(0xFF9E4313) : const Color(0xFF2F6A2C))),
        ),
      ]);
    }
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: C.pucat, borderRadius: BorderRadius.circular(16)),
      alignment: Alignment.centerLeft,
      child: content,
    );
  }

  Widget _step2() {
    final total = _count.values.fold(0, (a, b) => a + b);
    return Column(children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          children: [
            Text('Berapa ternak di ${_nama.text.trim()}?', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            for (final e in jenisTernak.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SoftCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: C.pucat,
                      child: Text(e.value.$1[0],
                          style: const TextStyle(color: C.bata, fontWeight: FontWeight.w700, fontSize: 20)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e.value.$1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                        Text(e.value.$2, style: const TextStyle(fontSize: 14, color: C.redup)),
                      ]),
                    ),
                    _Stepper(
                      value: _count[e.key]!,
                      onChanged: (v) => setState(() => _count[e.key] = v),
                    ),
                  ]),
                ),
              ),
            Container(
              height: 58,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(color: C.pucat, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                const Expanded(child: Text('Total ternak', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500))),
                Text('$total ekor', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: C.bata)),
              ]),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _pny,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))],
              style: const TextStyle(fontSize: 18),
              decoration: const InputDecoration(labelText: 'Nomor penyuluh (opsional)', hintText: '08xx xxxx xxxx'),
            ),
          ],
        ),
      ),
      Padding(
        padding: EdgeInsets.fromLTRB(24, 8, 24, 16 + MediaQuery.of(context).padding.bottom),
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : const Text('Simpan Kandang'),
        ),
      ),
    ]);
  }
}

/// Tombol − / + dengan angka yang bisa diketik langsung.
class _Stepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _Stepper({required this.value, required this.onChanged});

  Future<void> _type(BuildContext context) async {
    final c = TextEditingController(text: value == 0 ? '' : '$value');
    final v = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Jumlah ternak'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          style: const TextStyle(fontSize: 22),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 48)),
            onPressed: () => Navigator.pop(ctx, int.tryParse(c.text) ?? 0),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    if (v != null) onChanged(v.clamp(0, 9999));
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        _btn(Icons.remove_rounded, value > 0 ? () => onChanged(value - 1) : null),
        InkWell(
          onTap: () => _type(context),
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(child: Text('$value', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700))),
          ),
        ),
        _btn(Icons.add_rounded, () => onChanged(value + 1)),
      ]);

  Widget _btn(IconData i, VoidCallback? f) => IconButton.filled(
        onPressed: f,
        icon: Icon(i),
        style: IconButton.styleFrom(
          backgroundColor: C.pucat,
          foregroundColor: C.bata,
          disabledBackgroundColor: C.garis,
          minimumSize: const Size(44, 44),
        ),
      );
}

class _Done extends StatelessWidget {
  final int kandangId;
  const _Done({required this.kandangId});

  @override
  Widget build(BuildContext context) {
    return Consumer(builder: (context, ref, _) {
      final app = ref.watch(appProvider);
      return ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final k = app.byId(kandangId);
          final r = app.result(kandangId);
          return Scaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  const Spacer(),
                  Container(
                    width: 150,
                    height: 150,
                    decoration: const BoxDecoration(color: Color(0xFFE3B9AC), shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: const BoxDecoration(color: C.bata, shape: BoxShape.circle),
                      child: const Icon(Icons.check_rounded, color: Colors.white, size: 56),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text('Kandang terdaftar', style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 10),
                  Text(
                    'Kamu akan diberi kabar kalau status Gunung ${r?.volcanoName ?? 'terdekat'} berubah.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 17, color: C.redup),
                  ),
                  const SizedBox(height: 24),
                  if (k != null)
                    SoftCard(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        Row(children: [
                          const MountainIcon(),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(k.nama, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                              Text(
                                '${k.totalTernak} ekor${r != null ? ' · ${fmtKm(r.distanceKm)} km dari ${r.volcanoName}' : ''}',
                                style: const TextStyle(fontSize: 15, color: C.redup),
                              ),
                            ]),
                          ),
                        ]),
                        const Divider(height: 28, color: C.garis),
                        Row(children: [
                          const Expanded(child: Text('Keputusan saat ini', style: TextStyle(fontSize: 16, color: C.redup))),
                          if (r != null) DecisionPill(r.decision) else const Text('Memuat...'),
                        ]),
                      ]),
                    ),
                  const Spacer(),
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Ke Beranda'),
                  ),
                ]),
              ),
            ),
          );
        },
      );
    });
  }
}
