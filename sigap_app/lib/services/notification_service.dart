import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:timezone/timezone.dart' as tz;

import '../data/models/geo_extras.dart';
import '../data/models/kandang.dart';
import '../domain/risk_engine.dart';

/// Notifikasi lokal (tanpa server push). Satu channel `status_kandang`, importance high.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  void Function(int kandangId)? onTap;

  /// Ketuk notifikasi gerakan tanah: buka detail laporan.
  void Function(String reportId)? onTapGround;

  /// Ketuk notifikasi abu atau pengingat: buka Tanya SIGAP (topik, kandang, pemicu).
  void Function(String topic, int kandangId, String trigger)? onTapChat;

  /// Payload notifikasi yang membuka aplikasi dari keadaan tertutup.
  String? launchPayload;

  void handlePayload(String p) {
    if (p.startsWith('gm:')) return onTapGround?.call(p.substring(3));
    if (p.startsWith('chat:')) {
      final x = p.split(':');
      final id = x.length > 2 ? int.tryParse(x[2]) : null;
      if (x.length > 3 && id != null) onTapChat?.call(x[1], id, x[3]);
      return;
    }
    final id = int.tryParse(p);
    if (id != null) onTap?.call(id);
  }

  static const _channelId = 'status_kandang';
  static const _channelName = 'Status kandang';

  Future<void> init() async {
    if (kIsWeb) return;
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (r) => handlePayload(r.payload ?? ''),
    );
    try {
      final d = await _plugin.getNotificationAppLaunchDetails();
      if (d?.didNotificationLaunchApp == true) launchPayload = d!.notificationResponse?.payload;
    } catch (_) {/* tidak didukung */}
    _ready = true;
  }

  /// Android 13+: minta izin POST_NOTIFICATIONS. true jika diizinkan.
  Future<bool> requestPermission() async {
    if (!_ready) return false;
    final android =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.requestNotificationsPermission() ?? true;
  }

  Future<bool> enabled() async {
    if (!_ready) return false;
    final android =
        _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    return await android?.areNotificationsEnabled() ?? false;
  }

  /// Teks notifikasi sesuai tabel PRD.
  static (String, String) textFor(Kandang k, RiskResult r) {
    final lv = levelNames[r.level] ?? '';
    switch (r.decision) {
      case Decision.bersiap:
        return ('${r.volcanoName} naik ke $lv. Siapkan evakuasi ternak.', k.nama);
      case Decision.pindahkan:
        return (
          'Kandang ${k.nama} di zona bahaya. Pindahkan ternak hari ini.',
          '${r.volcanoName} Level ${levelRoman[r.level]} ($lv).'
        );
      case Decision.tinggalkan:
        return (
          'Status AWAS. Jangan kembali ke kandang ${k.nama}.',
          'Tinggalkan area dan menuju penampungan.'
        );
      case Decision.aman:
        return ('${k.nama}: aman', '${r.volcanoName} Level ${levelRoman[r.level]} ($lv).');
    }
  }

  Future<void> showDecision(Kandang k, RiskResult r) async {
    if (!_ready) return;
    final (title, body) = textFor(k, r);
    final high = r.decision.severity >= Decision.pindahkan.severity;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: 'Kabar saat keputusan untuk kandang berubah',
        importance: Importance.high,
        priority: high ? Priority.max : Priority.high,
        enableVibration: high,
        fullScreenIntent: r.decision == Decision.tinggalkan,
        category: high ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.status,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
    await _plugin.show(
        id: k.id, title: title, body: body, notificationDetails: details, payload: '${k.id}');
  }

  /// Teks PRD C2: "Laporan gerakan tanah baru di [kecamatan], [jarak] km dari kandangmu".
  static (String, String) groundText(Kandang k, NearGround n) => (
        'Laporan gerakan tanah baru di ${n.report.place}, ${n.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km dari kandangmu',
        '${k.nama}. Ketuk untuk membaca rekomendasi PVMBG.',
      );

  Future<void> showGround(Kandang k, NearGround n, {bool example = false}) async {
    if (!_ready) return;
    var (title, body) = groundText(k, n);
    if (example) body = 'CONTOH notifikasi. $body';
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'gerakan_tanah',
        'Gerakan tanah',
        channelDescription: 'Laporan gerakan tanah PVMBG di dekat kandang',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
      ),
    );
    // Id notifikasi terpisah dari id kandang supaya tidak menimpa notifikasi erupsi.
    final id = 100000 + (n.report.id.hashCode & 0xFFFF);
    await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: details,
        payload: example ? '${k.id}' : 'gm:${n.report.id}');
  }

  // ---------- Tanya SIGAP ----------
  static const _chatChannel = AndroidNotificationDetails(
    'cek_kondisi',
    'Cek kondisi ternak',
    channelDescription: 'Laporan abu PVMBG dan pengingat cek ulang ternak',
    importance: Importance.high,
    priority: Priority.high,
  );

  /// Pemicu chat dari laporan abu (VONA) gunung terdekat kandang. Hanya mengutip laporan, tanpa perkiraan arah.
  static (String, String) ashText(String kandang, String volcanoName, DateTime issued) => (
        'Laporan abu letusan Gunung $volcanoName',
        'PVMBG melaporkan abu pukul ${DateFormat('HH.mm').format(issued.toLocal())}. Mau cek pakan dan air ternak di $kandang?',
      );

  Future<void> showAsh(int kandangId, String kandang, String volcanoName, DateTime issued, {bool example = false}) async {
    if (!_ready) return;
    var (title, body) = ashText(kandang, volcanoName, issued);
    if (example) body = 'CONTOH notifikasi. $body';
    await _plugin.show(
      id: 300000 + kandangId,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(_chatChannel.channelId, _chatChannel.channelName,
            channelDescription: _chatChannel.channelDescription,
            importance: Importance.high,
            priority: Priority.high,
            styleInformation: BigTextStyleInformation(body)),
      ),
      payload: 'chat:pakan_air:$kandangId:vona',
    );
  }

  static (String, String) reminderText(int day, String kandang) => (
        'Sudah hari ke-$day sejak laporan abu. Cek ternak lagi?',
        'Kandang $kandang. Dampak abu bisa muncul belakangan.',
      );

  /// Pengingat cek ulang terjadwal (tetap muncul walau aplikasi ditutup).
  Future<void> scheduleReminder(int reminderId, int kandangId, int day, DateTime at, String kandang) async {
    if (!_ready) return;
    final (title, body) = reminderText(day, kandang);
    try {
      await _plugin.zonedSchedule(
        id: 200000 + reminderId,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at, tz.UTC),
        notificationDetails: const NotificationDetails(android: _chatChannel),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'chat:ternak:$kandangId:d$day',
      );
    } catch (_) {/* jadwal gagal: kartu pengingat di Beranda tetap ada */}
  }

  Future<void> cancelReminder(int reminderId) async {
    if (!_ready) return;
    await _plugin.cancel(id: 200000 + reminderId);
  }
}
