import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

import 'core/config.dart';
import 'core/db.dart';
import 'core/geo.dart';
import 'data/geo_repository.dart';
import 'data/kandang_repository.dart';
import 'data/magma_repository.dart';
import 'data/models/kandang.dart';
import 'data/models/geo_extras.dart';
import 'data/models/kandang_status.dart';
import 'data/models/shelter.dart';
import 'domain/risk_engine.dart';
import 'features/tanya_sigap/data/tanya_repository.dart';
import 'features/tanya_sigap/domain/check_engine.dart';
import 'services/location_service.dart';
import 'services/notification_service.dart';

/// Pesan singkat di atas layar saat keputusan berubah (selain notifikasi sistem).
class InAppBanner {
  final String title;
  final String body;
  final int kandangId;
  const InAppBanner(this.title, this.body, this.kandangId);
}

/// Laporan abu (VONA) terbaru gunung terdekat kandang: pemicu Tanya SIGAP dan pengingat cek ulang.
class AshEvent {
  final String volcanoCode;
  final String volcanoName;
  final DateTime issued;
  final bool simulated;
  const AshEvent(this.volcanoCode, this.volcanoName, this.issued, {this.simulated = false});

  /// Satu kejadian per gunung per hari, supaya VONA beruntun tidak membanjiri notifikasi.
  String get id {
    final d = issued.toLocal();
    return '$volcanoCode:${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
}

/// Argumen layar Tanya SIGAP.
class TanyaArgs {
  final String? topic;
  final int? kandangId;
  final String? trigger; // vona | d1, d3, ... (pengingat)
  const TanyaArgs({this.topic, this.kandangId, this.trigger});
}

/// Status aplikasi: kandang, status per kandang, simulasi, pengaturan.
/// Mesin aturan (risk_engine) dipanggil di sini untuk beranda, notifikasi, dan peringatan.
class AppController extends ChangeNotifier with WidgetsBindingObserver {
  final LocalStore store;
  final KandangRepository kandangRepo;
  final MagmaRepository magma;
  final NotificationService notif;
  final LocationService location;

  /// Foto puncak dan gerakan tanah (PRD 3 fitur baru). null = fitur mati (uji unit).
  final GeoRepository? geo;
  final navKey = GlobalKey<NavigatorState>();

  /// Tanya SIGAP (PRD Fitur AI): aturan + riwayat chat dan hasil cek di HP.
  late final TanyaRepository tanya = TanyaRepository(store);

  /// Laporan abu per kandang (7 hari terakhir). Simulasi disimpan terpisah, hanya di memori.
  final Map<int, AshEvent> ash = {};
  final Map<int, AshEvent> simAsh = {};
  AshEvent? ashFor(int kandangId) => simAsh[kandangId] ?? ash[kandangId];

  AppController({
    required this.store,
    required this.kandangRepo,
    required this.magma,
    required this.notif,
    required this.location,
    this.geo,
  });

  /// Laporan gerakan tanah dekat kandang (<= 25 km, <= 30 hari).
  List<NearGround> nearGround = [];

  List<Kandang> kandang = [];
  Map<int, KandangStatus> statuses = {};
  final Set<int> offline = {};
  final Map<int, Set<String>> _checks = {};
  bool loading = false;
  String? error;

  bool onboarded = false;
  bool bigText = false;
  bool notifOn = true;
  bool? notifGranted;
  bool? locationGranted;
  String penyuluh = '';

  /// Mode simulasi: kode gunung -> level paksa. Hanya di memori (PRD).
  bool simUnlocked = false;
  final Map<String, int> sim = {};
  bool get simActive => sim.isNotEmpty;

  InAppBanner? banner;
  Timer? _bannerT;
  bool warningOpen = false;
  final Map<int, double> _approachBase = {};

  // ---------- awal ----------
  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);
    notif.onTap = (id) => openDetail(id);
    notif.onTapGround = (id) => openGround(id);
    notif.onTapChat = (topic, id, trigger) => openChat(topic: topic, kandangId: id, trigger: trigger);
    onboarded = await store.getSetting('onboarded') == '1';
    bigText = await store.getSetting('big_text') == '1';
    notifOn = await store.getSetting('notif_on') != '0';
    penyuluh = await store.getSetting('penyuluh') ?? '';
    simUnlocked = await store.getSetting('sim_unlocked') == '1';
    kandang = await kandangRepo.all();
    statuses = await store.statusCache();
    await tanya.load();
    // Laporan gerakan tanah terakhir yang tersimpan (tanpa jaringan, tanpa notifikasi).
    if (geo != null && kandang.isNotEmpty) {
      final saved = await geo!.savedGroundReports();
      nearGround = nearGroundReports(saved, kandang);
    }
    notifGranted = await notif.enabled();
    locationGranted = await location.hasPermission();
    notifyListeners();
  }

  /// PRD C2: ambil daftar laporan (cache 1 jam), saring jarak dan umur,
  /// notifikasi sekali untuk laporan dekat yang baru pertama kali terlihat.
  Future<void> refreshGround({bool force = false}) async {
    final g = geo;
    if (g == null || kandang.isEmpty) {
      nearGround = [];
      return;
    }
    final reports = await g.groundReports(force: force);
    nearGround = nearGroundReports(reports, kandang);
    final seen = await g.seenGround();
    final firstRun = await store.getSetting('ground:init') != '1';
    var changed = false;
    for (final n in nearGround) {
      if (seen.add(n.report.id)) {
        changed = true;
        if (notifOn && !firstRun) {
          final k = byId(n.kandangId);
          if (k != null) await notif.showGround(k, n);
        }
      }
    }
    if (changed) await g.saveSeenGround(seen);
    if (firstRun) await store.setSetting('ground:init', '1');
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // PRD: status dicek saat aplikasi dibuka dan saat tombol muat ulang ditekan.
    if (state == AppLifecycleState.resumed && onboarded && kandang.isNotEmpty) refresh();
  }

  // ---------- hasil per kandang ----------
  RiskResult? result(int kandangId) {
    final s = statuses[kandangId];
    return s == null ? null : evaluate(kandangId, s, simulated: sim);
  }

  Kandang? byId(int id) {
    for (final k in kandang) {
      if (k.id == id) return k;
    }
    return null;
  }

  /// Kandang dengan keputusan paling berat (untuk kartu utama dan peta).
  Kandang? get worst {
    if (kandang.isEmpty) return null;
    final list = [...kandang]..sort((a, b) =>
        (result(b.id)?.decision.severity ?? -1).compareTo(result(a.id)?.decision.severity ?? -1));
    return list.first;
  }

  DateTime? get lastUpdate {
    DateTime? t;
    for (final s in statuses.values) {
      if (t == null || s.fetchedAt.isBefore(t)) t = s.fetchedAt;
    }
    return t;
  }

  // ---------- muat ulang ----------
  Future<void> refresh() async {
    if (loading || kandang.isEmpty) return;
    loading = true;
    error = null;
    notifyListeners();
    var failed = 0;
    await Future.wait(kandang.map((k) async {
      final r = await magma.lookup(k.lat, k.lng);
      if (r.status != null && !r.offline) {
        statuses[k.id] = r.status!;
        offline.remove(k.id);
        await store.putStatus(k.id, r.status!);
        if (k.gunungKode != r.status!.volcanoCode) {
          await store.setKandangMeta(k.id, gunungKode: r.status!.volcanoCode);
        }
      } else {
        failed++;
        offline.add(k.id);
        // Belum ada cache sama sekali: pakai data cadangan bawaan aplikasi.
        if (statuses[k.id] == null && r.status != null) {
          statuses[k.id] = r.status!;
          await store.putStatus(k.id, r.status!);
        }
      }
    }));
    if (failed > 0) {
      error = 'Server tidak terjangkau. Menampilkan data terakhir yang tersimpan.';
    }
    kandang = await kandangRepo.all();
    loading = false;
    await _evaluateAll();
    notifyListeners();
    try {
      await refreshGround();
    } catch (_) {/* gerakan tanah tidak boleh menggagalkan status erupsi */}
    try {
      await refreshAsh();
    } catch (_) {/* laporan abu tidak boleh menggagalkan status erupsi */}
  }

  /// PRD Tanya SIGAP: laporan abu baru untuk gunung terdekat kandang membuka chat
  /// "Mau cek pakan dan air?" lewat notifikasi, sekali per gunung per hari per kandang.
  Future<void> refreshAsh() async {
    final now = DateTime.now();
    final seenRaw = await store.getSetting('ash:seen');
    final seen = <String>{...?(seenRaw?.split('\n'))};
    final firstRun = seenRaw == null;
    var changed = false;
    for (final k in kandang) {
      final r = result(k.id);
      if (r == null) continue;
      final info = await magma.recentAsh(r.volcanoCode);
      if (info == null || now.difference(info.issued).inDays > 7) {
        ash.remove(k.id);
        continue;
      }
      final ev = AshEvent(r.volcanoCode, r.volcanoName, info.issued);
      ash[k.id] = ev;
      if (seen.add('${k.id}|${ev.id}')) {
        changed = true;
        if (notifOn && !firstRun) await notif.showAsh(k.id, k.nama, ev.volcanoName, ev.issued);
      }
    }
    if (changed || firstRun) await store.setSetting('ash:seen', seen.skip(seen.length > 300 ? seen.length - 300 : 0).join('\n'));
    notifyListeners();
  }

  /// Bandingkan keputusan baru dengan yang tersimpan; notifikasi hanya jika makin berat.
  Future<void> _evaluateAll() async {
    int? warnFor;
    for (final k in kandang) {
      final r = result(k.id);
      if (r == null) continue;
      final prev = DecisionX.parse(k.lastDecision);
      if (prev != null && r.decision.severity > prev.severity) {
        if (notifOn) await notif.showDecision(k, r);
        final (t, b) = NotificationService.textFor(k, r);
        _showBanner(InAppBanner(t, b, k.id));
        if (r.decision == Decision.tinggalkan) warnFor ??= k.id;
      }
      if (prev != r.decision) {
        await kandangRepo.saveDecision(k.id, r.decision.label);
      }
    }
    kandang = await kandangRepo.all();
    await _updateWatch();
    // PRD: TINGGALKAN = notifikasi layar penuh. Saat aplikasi terbuka, buka layar peringatan.
    if (warnFor != null) openWarning(warnFor);
  }

  void _showBanner(InAppBanner b) {
    banner = b;
    _bannerT?.cancel();
    _bannerT = Timer(const Duration(seconds: 7), () {
      banner = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void dismissBanner() {
    banner = null;
    notifyListeners();
  }

  // ---------- peringatan "Jangan Naik" ----------
  bool _dangerous(Kandang k) {
    final r = result(k.id);
    if (r == null || r.level < 3) return false;
    // Kandang di dalam radius; jika radius tak terbaca, pakai zona rawan.
    return r.inRadius == true || (r.inRadius == null && r.inZone == true);
  }

  Future<void> _updateWatch() async {
    final any = kandang.any(_dangerous);
    if (any && !location.watching) {
      _approachBase.clear();
      await location.watch(_onMove);
    } else if (!any && location.watching) {
      await location.stop();
      _approachBase.clear();
    }
  }

  void _onMove(Position p) {
    for (final k in kandang.where(_dangerous)) {
      final d = haversineKm(p.latitude, p.longitude, k.lat, k.lng);
      final base = _approachBase.putIfAbsent(k.id, () => d);
      if (base - d > Config.warnApproachKm) {
        _approachBase[k.id] = d;
        openWarning(k.id);
        return;
      }
      // Menjauh: posisi acuan ikut bergeser supaya mendekat lagi tetap terdeteksi.
      if (d > base) _approachBase[k.id] = d;
    }
  }

  void openWarning(int kandangId) {
    if (warningOpen) return;
    final nav = navKey.currentState;
    if (nav == null) return;
    warningOpen = true;
    HapticFeedback.vibrate();
    nav.pushNamed('/warning', arguments: kandangId).then((_) {
      warningOpen = false;
      final p = location.last;
      final k = byId(kandangId);
      if (p != null && k != null) {
        _approachBase[kandangId] = haversineKm(p.latitude, p.longitude, k.lat, k.lng);
      }
    });
  }

  void openGround(String reportId) {
    for (final n in nearGround) {
      if (n.report.id == reportId) {
        navKey.currentState?.pushNamed('/ground', arguments: n);
        return;
      }
    }
  }

  /// Buka Tanya SIGAP. Dari notifikasi: topik dan pemicu (laporan abu atau pengingat).
  void openChat({String? topic, int? kandangId, String? trigger}) {
    final nav = navKey.currentState;
    if (nav == null) return;
    nav.pushNamed('/tanya', arguments: TanyaArgs(topic: topic, kandangId: kandangId, trigger: trigger));
  }

  /// Notifikasi yang membuka aplikasi dari keadaan tertutup: jalankan sekali setelah Beranda tampil.
  void consumeLaunchPayload() {
    final p = notif.launchPayload;
    if (p == null) return;
    notif.launchPayload = null;
    notif.handlePayload(p);
  }

  /// Konteks MAGMA untuk mesin cek: level (termasuk simulasi) dan kandang di zona bahaya.
  MagmaContext magmaFor(int kandangId) {
    final r = result(kandangId);
    if (r == null) return const MagmaContext();
    return MagmaContext(level: r.level, inZone: r.inRadius == true || r.inZone == true);
  }

  /// Status Awas, atau kandang harus dikosongkan: jangan beri langkah yang butuh pergi ke kandang.
  bool stayAway(int kandangId) {
    final r = result(kandangId);
    if (r == null) return false;
    return r.level >= 4 || r.decision == Decision.pindahkan || r.decision == Decision.tinggalkan;
  }

  void openDetail(int kandangId) {
    if (byId(kandangId) == null) return;
    navKey.currentState?.pushNamed('/detail', arguments: kandangId);
  }

  // ---------- kandang ----------
  Future<int> addKandang({
    required String nama,
    required double lat,
    required double lng,
    required List<Ternak> ternak,
    KandangStatus? status,
    String? penyuluhBaru,
  }) async {
    final id = await kandangRepo.add(
        nama: nama, lat: lat, lng: lng, ternak: ternak, gunungKode: status?.volcanoCode);
    if (status != null) {
      statuses[id] = status;
      await store.putStatus(id, status);
      final r = evaluate(id, status, simulated: sim);
      await kandangRepo.saveDecision(id, r.decision.label);
    }
    if (penyuluhBaru != null && penyuluhBaru.trim().isNotEmpty) {
      penyuluh = penyuluhBaru.trim();
      await store.setSetting('penyuluh', penyuluh);
    }
    kandang = await kandangRepo.all();
    await _updateWatch();
    notifyListeners();
    return id;
  }

  Future<void> deleteKandang(int id) async {
    await kandangRepo.remove(id);
    statuses.remove(id);
    _checks.remove(id);
    _checksLoaded.remove(id);
    for (final r in tanya.reminders.where((r) => r.kandangId == id)) {
      await notif.cancelReminder(r.id);
    }
    await tanya.removeKandang(id);
    ash.remove(id);
    simAsh.remove(id);
    kandang = await kandangRepo.all();
    await _updateWatch();
    notifyListeners();
  }

  // ---------- Tanya SIGAP ----------
  /// Simpan hasil cek, tutup pengingat yang jatuh tempo, dan jadwalkan cek ulang
  /// hari ke-1, 3, 7, 10, 14, 21 bila ada laporan abu untuk gunung kandang ini.
  Future<void> saveCheck(CheckRecord c) async {
    final now = DateTime.now();
    await tanya.addCheck(c);
    await tanya.closeDue(c.kandangId, now);
    final ev = ashFor(c.kandangId);
    final k = byId(c.kandangId);
    if (ev != null && k != null && !ev.simulated) {
      final rules = await tanya.rules();
      final created = await tanya.addFollowups(c.kandangId, ev.id, ev.issued.toLocal(), rules.followupDays, now: now);
      if (notifOn) {
        for (final r in created) {
          await notif.scheduleReminder(r.id, r.kandangId, r.dueDay, r.dueAt, k.nama);
        }
      }
    }
    notifyListeners();
  }

  /// Pengingat cek ulang yang sudah jatuh tempo (kartu Beranda), atau null.
  Reminder? get reminderDue => tanya.due(DateTime.now(), (id) => byId(id) != null);

  // ---------- checklist ----------
  final Set<int> _checksLoaded = {};

  Set<String> checks(int kandangId) {
    final s = _checks.putIfAbsent(kandangId, () => {});
    if (_checksLoaded.add(kandangId)) {
      // Gabungkan, jangan timpa: centang yang baru diketuk tidak boleh hilang.
      kandangRepo.checklistDone(kandangId).then((saved) {
        // Kandang bisa sudah dihapus sebelum data selesai dibaca.
        _checks[kandangId]?.addAll(saved);
        notifyListeners();
      });
    }
    return s;
  }

  Future<void> toggleCheck(int kandangId, int level, int item) async {
    final s = _checks.putIfAbsent(kandangId, () => {});
    if (_checksLoaded.add(kandangId)) s.addAll(await kandangRepo.checklistDone(kandangId));
    final key = '$level.$item';
    final done = !s.contains(key);
    done ? s.add(key) : s.remove(key);
    notifyListeners();
    await kandangRepo.setChecklist(kandangId, level, item, done);
  }

  // ---------- penampungan ----------
  static const maksJarakPenampunganKm = 50.0;

  /// Penampungan di luar radius bahaya didahulukan, lalu yang terdekat dari kandang.
  /// Yang lebih jauh dari [maksJarakPenampunganKm] tidak disarankan.
  Future<List<ShelterOption>> sheltersFor(Kandang k) async {
    final r = result(k.id);
    final list = [
      for (final s in await magma.shelters())
        if (haversineKm(k.lat, k.lng, s.lat, s.lng) <= maksJarakPenampunganKm)
          ShelterOption(
          s,
          haversineKm(k.lat, k.lng, s.lat, s.lng),
          r == null || r.radiusKm == null
              ? true
              : haversineKm(r.status.volcanoLat, r.status.volcanoLng, s.lat, s.lng) > r.radiusKm!,
        ),
    ];
    list.sort((a, b) {
      if (a.outsideRadius != b.outsideRadius) return a.outsideRadius ? -1 : 1;
      return a.distanceKm.compareTo(b.distanceKm);
    });
    return list;
  }

  // ---------- izin & pengaturan ----------
  Future<void> requestPermissions() async {
    notifGranted = await notif.requestPermission();
    locationGranted = await location.requestPermission();
    notifyListeners();
  }

  Future<void> finishOnboarding() async {
    onboarded = true;
    await store.setSetting('onboarded', '1');
    notifyListeners();
  }

  Future<void> setBigText(bool v) async {
    bigText = v;
    await store.setSetting('big_text', v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setNotifOn(bool v) async {
    notifOn = v;
    await store.setSetting('notif_on', v ? '1' : '0');
    if (v && notifGranted != true) notifGranted = await notif.requestPermission();
    notifyListeners();
  }

  Future<void> setPenyuluh(String v) async {
    penyuluh = v.trim();
    await store.setSetting('penyuluh', penyuluh);
    notifyListeners();
  }

  Future<void> unlockSim() async {
    simUnlocked = true;
    await store.setSetting('sim_unlocked', '1');
    notifyListeners();
  }

  /// Daftar gunung dari kandang yang terdaftar (pilihan di mode simulasi).
  List<(String, String)> get simVolcanoes {
    final seen = <String, String>{};
    for (final s in statuses.values) {
      seen[s.volcanoCode] = s.volcanoName;
    }
    return seen.entries.map((e) => (e.key, e.value)).toList();
  }

  Future<void> setSim(String code, int level) async {
    sim[code] = level;
    notifyListeners();
    await _evaluateAll();
    notifyListeners();
  }

  Future<void> clearSim() async {
    sim.clear();
    simAsh.clear();
    await _evaluateAll();
    notifyListeners();
  }

  /// Uji notifikasi sungguhan di HP (contoh teks PRD).
  Future<void> testNotification() async {
    final k = worst;
    if (k == null) return;
    final r = result(k.id);
    if (r == null) return;
    await notif.showDecision(k, r);
  }

  /// Contoh notifikasi laporan gerakan tanah (layar 12). Memakai laporan dekat bila ada.
  Future<void> testGroundNotification() async {
    final k = worst;
    if (k == null) return;
    final n = nearGround.isNotEmpty
        ? nearGround.first
        : NearGround(
            GroundReport(id: 'contoh', title: 'Contoh laporan', lat: k.lat, lng: k.lng, district: 'contoh'),
            k.id,
            3.2);
    await notif.showGround(k, n, example: nearGround.isEmpty);
  }

  /// Contoh laporan abu (demo PRD Tanya SIGAP): notifikasi yang membuka chat "Mau cek pakan dan air?".
  /// Hanya di memori dan diberi label CONTOH.
  Future<void> testAshNotification() async {
    final k = worst;
    if (k == null) return;
    final r = result(k.id);
    if (r == null) return;
    final ev = AshEvent(r.volcanoCode, r.volcanoName, DateTime.now(), simulated: true);
    simAsh[k.id] = ev;
    notifyListeners();
    await notif.showAsh(k.id, k.nama, ev.volcanoName, ev.issued, example: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    location.stop();
    super.dispose();
  }
}
