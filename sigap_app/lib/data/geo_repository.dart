import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../core/api_client.dart';
import '../core/config.dart';
import '../core/db.dart';
import '../core/geo.dart';
import 'models/geo_extras.dart';
import 'models/kandang.dart';

/// Hasil daftar kamera: frame + apakah dari simpanan HP (offline).
class CameraSet {
  final List<CameraFrame> frames;
  final bool offline;
  const CameraSet(this.frames, {this.offline = false});
}

/// Fitur PRD 3 fitur baru: foto puncak (kamera PVMBG) dan laporan gerakan tanah.
/// Semua lewat SIGAP API; simpanan terakhir disimpan di HP agar tetap tampil saat offline.
class GeoRepository {
  final ApiClient api;
  final LocalStore store;
  GeoRepository(this.api, this.store);

  final _cams = <String, (DateTime, List<CameraFrame>)>{};
  List<GroundReport>? _ground;
  DateTime? _groundAt;
  final _details = <String, GroundDetail>{};

  // ---------- kamera ----------

  /// Daftar kamera untuk satu gunung (cache 5 menit). Gunung tanpa kamera -> daftar kosong.
  Future<CameraSet> cameras(String code) async {
    final c = _cams[code];
    if (c != null && DateTime.now().difference(c.$1) < const Duration(minutes: 5)) return CameraSet(c.$2);
    try {
      final body = await api.cameras(code);
      final frames = [
        for (final x in (body['data'] as List? ?? const []))
          if (x is Map) CameraFrame.fromApi(Map<String, dynamic>.from(x)),
      ].whereType<CameraFrame>().toList();
      _cams[code] = (DateTime.now(), frames);
      // Daftar disimpan segera; gambarnya disimpan saat ditampilkan (server foto sering lambat,
      // jadi kartu tidak boleh menunggu unduhan selesai).
      await store.setSetting(
          'cam:$code', frames.isEmpty ? null : jsonEncode([for (final f in frames) f.toJson()]));
      return CameraSet(frames);
    } on ApiException catch (e) {
      if (!e.network) return const CameraSet([]);
      return CameraSet(await _savedCameras(code), offline: true);
    }
  }

  /// Offline: hanya kamera yang fotonya benar-benar tersimpan, dengan waktu ambil foto itu.
  Future<List<CameraFrame>> _savedCameras(String code) async {
    final raw = await store.getSetting('cam:$code');
    if (raw == null) return const [];
    try {
      final out = <CameraFrame>[];
      for (final j in jsonDecode(raw) as List) {
        final f = CameraFrame.fromJson(Map<String, dynamic>.from(j as Map));
        final file = await _imageFile(f.id);
        if (file == null || !await file.exists()) continue;
        final t = await store.getSetting('camt:${f.id}');
        out.add(f.withCapturedAt(t == null ? null : DateTime.tryParse(t)));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// Muat ulang satu kamera (dibatasi di layar: sekali per 30 detik).
  Future<CameraFrame?> reloadCamera(String code, CameraFrame f) async {
    try {
      final body = await api.cameraDetail(f.id);
      final d = body['data'];
      final nf = d is Map ? CameraFrame.fromApi(Map<String, dynamic>.from(d)) : null;
      if (nf == null) return null;
      final list = _cams[code]?.$2;
      if (list != null) {
        final i = list.indexWhere((x) => x.id == nf.id);
        if (i >= 0) list[i] = nf;
      }
      return nf;
    } on ApiException {
      return null;
    }
  }

  // ---------- gambar kamera ----------

  final _images = <String, Uint8List>{}; // url -> byte
  final _loading = <String, Future<Uint8List?>>{};

  /// Byte gambar yang sudah ada di memori (tampil tanpa menunggu).
  Uint8List? cachedImage(CameraFrame f) => _images[f.url];

  /// Unduh foto (coba 2 kali) lalu simpan di HP. Jika gagal, pakai foto tersimpan.
  Future<Uint8List?> imageBytes(CameraFrame f) {
    final hit = _images[f.url];
    if (hit != null) return Future.value(hit);
    // Kurung kurawal wajib: `=> _loading.remove(..)` mengembalikan future ini sendiri,
    // sehingga whenComplete menunggu dirinya sendiri dan foto tidak pernah tampil.
    return _loading[f.url] ??= _download(f).whenComplete(() {
      _loading.remove(f.url);
    });
  }

  Future<Uint8List?> _download(CameraFrame f) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final b = await api.bytes(cameraImageUrl(f.url, Config.apiUrl));
        if (b.isEmpty) continue;
        final bytes = Uint8List.fromList(b);
        if (_images.length >= 24) _images.remove(_images.keys.first);
        _images[f.url] = bytes;
        await _saveImage(f, bytes);
        return bytes;
      } on ApiException {
        // coba sekali lagi
      }
    }
    try {
      final file = await _imageFile(f.id);
      if (file != null && await file.exists()) return await file.readAsBytes();
    } catch (_) {}
    return null;
  }

  Future<File?> _imageFile(String id) async {
    if (kIsWeb) return null;
    final dir = Directory(p.join(await getDatabasesPath(), 'kamera'));
    await dir.create(recursive: true);
    return File(p.join(dir.path, '${id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.jpg'));
  }

  Future<void> _saveImage(CameraFrame f, Uint8List bytes) async {
    try {
      final file = await _imageFile(f.id);
      if (file == null) return;
      await file.writeAsBytes(bytes, flush: true);
      await store.setSetting('camt:${f.id}', f.capturedAt?.toIso8601String());
    } catch (_) {/* simpanan offline opsional */}
  }

  // ---------- gerakan tanah ----------

  /// 15 laporan terbaru se-Indonesia, diambil ulang paling cepat tiap 1 jam.
  Future<List<GroundReport>> groundReports({bool force = false}) async {
    final fresh = _groundAt != null &&
        DateTime.now().difference(_groundAt!) < const Duration(minutes: Config.groundRefreshMin);
    if (_ground != null && fresh && !force) return _ground!;
    try {
      final body = await api.groundMovements();
      final list = [
        for (final x in (body['data'] as List? ?? const []))
          if (x is Map) GroundReport.fromApi(Map<String, dynamic>.from(x)),
      ].whereType<GroundReport>().toList();
      _ground = list;
      _groundAt = DateTime.now();
      await store.setSetting('ground:list', jsonEncode([for (final g in list) g.toJson()]));
      return list;
    } on ApiException {
      return _ground ?? await savedGroundReports();
    }
  }

  /// Daftar terakhir yang tersimpan di HP (tanpa jaringan).
  Future<List<GroundReport>> savedGroundReports() async {
    final raw = await store.getSetting('ground:list');
    if (raw == null) return const [];
    try {
      return [
        for (final j in jsonDecode(raw) as List) GroundReport.fromApi(Map<String, dynamic>.from(j as Map)),
      ].whereType<GroundReport>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<GroundDetail?> groundDetail(String id) async {
    if (_details[id] != null) return _details[id];
    try {
      final body = await api.groundMovement(id);
      final d = body['data'];
      if (d is! Map) return null;
      return _details[id] = GroundDetail.fromApi(Map<String, dynamic>.from(d));
    } on ApiException {
      return null;
    }
  }

  /// Id laporan yang sudah pernah memicu notifikasi (supaya hanya sekali).
  Future<Set<String>> seenGround() async {
    final raw = await store.getSetting('ground:seen');
    if (raw == null) return {};
    try {
      return {for (final x in jsonDecode(raw) as List) '$x'};
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSeenGround(Set<String> ids) =>
      store.setSetting('ground:seen', jsonEncode(ids.toList()));
}

/// Laporan dekat kandang: <= 25 km dan terbit <= 30 hari (PRD C2). Satu laporan
/// hanya dicantumkan sekali, untuk kandang terdekat.
List<NearGround> nearGroundReports(List<GroundReport> reports, List<Kandang> kandang, {DateTime? now}) {
  final t = now ?? DateTime.now();
  final out = <NearGround>[];
  for (final g in reports) {
    if (g.time == null || t.difference(g.time!) > const Duration(days: Config.groundMaxDays)) continue;
    NearGround? best;
    for (final k in kandang) {
      final d = haversineKm(k.lat, k.lng, g.lat, g.lng);
      if (d <= Config.groundNearKm && (best == null || d < best.distanceKm)) best = NearGround(g, k.id, d);
    }
    if (best != null) out.add(best);
  }
  out.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
  return out;
}
