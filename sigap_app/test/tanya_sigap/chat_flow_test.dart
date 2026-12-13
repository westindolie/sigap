import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/app_controller.dart';
import 'package:sigap_app/core/api_client.dart';
import 'package:sigap_app/core/db.dart';
import 'package:sigap_app/data/kandang_repository.dart';
import 'package:sigap_app/data/magma_repository.dart';
import 'package:sigap_app/data/models/kandang.dart';
import 'package:sigap_app/data/models/kandang_status.dart';
import 'package:sigap_app/features/tanya_sigap/domain/check_engine.dart';
import 'package:sigap_app/features/tanya_sigap/domain/knowledge.dart';
import 'package:sigap_app/features/tanya_sigap/presentation/chat_controller.dart';
import 'package:sigap_app/services/location_service.dart';
import 'package:sigap_app/services/notification_service.dart';

KandangStatus merapi(int level) => KandangStatus(
      volcanoCode: 'MER',
      volcanoName: 'Merapi',
      volcanoLat: -7.542,
      volcanoLng: 110.442,
      officialLevel: level,
      distanceKm: 5,
      radiusKm: 7,
      inRadius: true,
      inZone: true,
      fetchedAt: DateTime.utc(2026, 12, 11),
    );

/// Tanpa jaringan sama sekali (uji offline / mode pesawat).
class OfflineMagma extends MagmaRepository {
  OfflineMagma() : super(ApiClient(baseUrl: 'http://127.0.0.1:1'));
  @override
  Future<StatusLookup> lookup(double lat, double lng) async =>
      const StatusLookup(offline: true, problem: 'Server tidak terjangkau');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppController app;
  late MemoryStore store;
  late CheckRules rules;
  late int kid;

  setUp(() async {
    store = MemoryStore();
    app = AppController(
      store: store,
      kandangRepo: KandangRepository(store),
      magma: OfflineMagma(),
      notif: NotificationService(),
      location: LocationService(),
    );
    await app.init();
    kid = await app.addKandang(
      nama: 'Pak Darman',
      lat: -7.587,
      lng: 110.442,
      ternak: const [Ternak('sapi', 6), Ternak('kambing', 10)],
      status: merapi(2),
    );
    rules = await app.tanya.rules();
  });

  Future<ChatController> open() async {
    final c = ChatController(app, rules, kandangId: kid);
    await c.start();
    return c;
  }

  Future<void> tapAction(ChatController c, String action) async {
    final r = c.replies.firstWhere((r) => r.action == action, orElse: () => throw StateError('$action tidak ada: ${c.replies.map((r) => r.action)}'));
    await c.tap(r);
  }

  String lastStatus(ChatController c) => c.messages.lastWhere((m) => m.type == 'result_card').payload['status'] as String;

  test('pembuka: sapaan, status gunung, 5 tombol topik', () async {
    final c = await open();
    expect(c.messages.first.text, contains('mau cek apa'));
    expect(c.messages.first.text, contains('Merapi Level II'));
    expect(c.replies.map((r) => r.action), [
      'topic:ternak',
      'topic:kandang',
      'topic:pakan_air',
      'topic:evakuasi',
      'topic:mati_hilang',
    ]);
  });

  test('uji offline: 5 topik sampai kartu hasil, tersimpan di riwayat', () async {
    final c = await open();
    var emergencies = 0;
    c.onEmergency = (_) => emergencies++;

    // Pakan dan air: "air tercampur abu: Ya" -> Tindak hari ini.
    await tapAction(c, 'topic:pakan_air');
    expect(c.messages.last.type, 'question');
    expect(c.messages.last.payload['total'], 5);
    await tapAction(c, 'answer:tidak');
    await tapAction(c, 'answer:ya');
    for (var i = 0; i < 3; i++) {
      await tapAction(c, 'answer:tidak');
    }
    expect(lastStatus(c), 'tindak');
    final card = c.messages.last.payload;
    expect(card['sources'], containsAll(['U-01', 'R:pasal-28']));
    expect(card['card_ids'], contains('card_air_bersih'));

    // Kandang: semua tidak -> Aman. Topik lain langsung tersedia setelah hasil.
    await tapAction(c, 'topic:kandang');
    for (var i = 0; i < 4; i++) {
      await tapAction(c, 'answer:tidak');
    }
    expect(lastStatus(c), 'aman');

    // Ternak: pilih jenis dan umur, "roboh: Ya" -> Darurat, layar penuh.
    await tapAction(c, 'topic:ternak');
    await tapAction(c, 'species:sapi');
    await tapAction(c, 'age:dewasa');
    await tapAction(c, 'answer:ya');
    expect(lastStatus(c), 'darurat');
    expect(emergencies, 1);

    // Evakuasi: kondisi ternak belum dicek -> Pantau + tawaran cek ternak.
    await tapAction(c, 'topic:evakuasi');
    for (final a in ['ya', 'ya', 'ya', 'tidak', 'ya', 'ya']) {
      await tapAction(c, 'answer:$a');
    }
    expect(lastStatus(c), 'pantau');
    expect(c.replies.first.action, 'topic:ternak');

    // Mati/hilang.
    await tapAction(c, 'topic:mati_hilang');
    await tapAction(c, 'choice:mati');
    await tapAction(c, 'species:kambing');
    expect(lastStatus(c), 'tindak');

    expect(app.tanya.checks.length, 5);
    expect(app.tanya.checks.map((x) => x.topic).toSet(), rules.topics.keys.toSet());
    final saved = await app.tanya.messages(c.sessionId);
    expect(saved.length, c.messages.length);
    expect((await store.rows('checks')).length, 5);
  });

  test('teks bebas: kata bahaya, router, guardrail, tidak tahu', () async {
    final c = await open();
    String? emergency;
    c.onEmergency = (r) => emergency = r;

    await c.send('sapi saya roboh');
    expect(c.messages.last.type, 'emergency');
    expect(emergency, contains('roboh'));

    await c.send('atap kandang bocor');
    expect(c.replies.first.action, 'topic:kandang');

    await c.send('obat apa yang bagus?');
    expect(c.messages.last.text, contains('tanyakan ke petugas'));
    expect(c.replies.first.action, 'call');

    await c.send('harga cabai di pasar');
    expect(c.messages.last.text, contains('belum punya panduan'));

    await c.send('kapan ternak boleh pulang?');
    expect(c.messages.any((m) => (m.payload['src'] as List?)?.contains('P-21') == true), isTrue);
  });

  test('jawaban diketik di tengah cek terpandu', () async {
    final c = await open();
    await tapAction(c, 'topic:kandang');
    await c.send('iya');
    await c.send('ga');
    await c.send('ga tau');
    await c.send('tidak');
    expect(lastStatus(c), 'tindak');
    expect(app.tanya.checks.last.answers.values.map((a) => a.name), ['ya', 'tidak', 'tidakTahu', 'tidak']);
  });

  test('Awas + zona bahaya: kandang langsung Darurat, semua balasan "Jangan kembali ke kandang"', () async {
    await app.setSim('MER', 4);
    final c = await open();
    expect(c.stayAway, isTrue);
    expect(c.messages.first.text, contains(stayAwayText));
    await tapAction(c, 'topic:kandang');
    expect(c.messages.where((m) => m.type == 'question'), isEmpty);
    expect(lastStatus(c), 'darurat');
    expect(c.messages.last.payload['stay_away'], isTrue);
    await c.send('kandang kotor kena abu');
    expect(c.messages.where((m) => m.role == 'bot' && m.type == 'text').last.text, isNotEmpty);
    final botTexts = c.messages.where((m) => m.role == 'bot' && m.type == 'text').toList();
    expect(botTexts.any((m) => m.text.contains(stayAwayText)), isTrue);
  });

  test('pengingat hari ke-1, 3, 7, 10, 14, 21 setelah laporan abu', () async {
    final ashDay = DateTime.now().subtract(const Duration(days: 2));
    app.ash[kid] = AshEvent('MER', 'Merapi', ashDay);
    final c = await open();
    await tapAction(c, 'topic:pakan_air');
    for (var i = 0; i < 5; i++) {
      await tapAction(c, 'answer:tidak');
    }
    // Hari ke-1 sudah lewat: tersisa 3, 7, 10, 14, 21.
    expect(app.tanya.reminders.map((r) => r.dueDay), [3, 7, 10, 14, 21]);
    expect(app.tanya.checks.last.ashEventId, AshEvent('MER', 'Merapi', ashDay).id);
    expect(app.reminderDue, isNull);
    // Cek ulang setelah hari ke-3 menutup pengingat yang jatuh tempo.
    final later = DateTime(ashDay.year, ashDay.month, ashDay.day + 3, 9);
    expect(app.tanya.due(later, (_) => true)?.dueDay, 3);
    await app.tanya.closeDue(kid, later);
    expect(app.tanya.due(later, (_) => true), isNull);
    expect(app.tanya.next(later, (_) => true)?.dueDay, 7);
  });

  test('abu simulasi tidak membuat pengingat sungguhan', () async {
    app.simAsh[kid] = AshEvent('MER', 'Merapi', DateTime.now(), simulated: true);
    final c = await open();
    await tapAction(c, 'topic:kandang');
    for (var i = 0; i < 4; i++) {
      await tapAction(c, 'answer:tidak');
    }
    expect(app.tanya.reminders, isEmpty);
  });

  test('hapus kandang ikut menghapus hasil cek dan pengingat', () async {
    app.ash[kid] = AshEvent('MER', 'Merapi', DateTime.now());
    final c = await open();
    await tapAction(c, 'topic:kandang');
    for (var i = 0; i < 4; i++) {
      await tapAction(c, 'answer:tidak');
    }
    expect(app.tanya.reminders, isNotEmpty);
    await app.deleteKandang(kid);
    expect(app.tanya.checks, isEmpty);
    expect(app.tanya.reminders, isEmpty);
    expect(await store.rows('checks'), isEmpty);
  });

  test('riwayat formulir lama dipindah ke tabel checks', () async {
    await store.setSetting(
        'health:history',
        '[{"id":"1","kandang_id":$kid,"species":"sapi","age_group":"dewasa","status":"hidup",'
            '"answers":{"rf_roboh":"tidak","s_tidak_makan":"ya"},"level":"cek_hari_ini","reasons":["s_tidak_makan"],'
            '"card_ids":["card_pisahkan_sakit"],"rules_version":"0.3","created_at":"2026-12-12T10:00:00.000"}]');
    await app.tanya.load();
    final m = app.tanya.checks.single;
    expect(m.topic, 'ternak');
    expect(m.status.key, 'tindak');
    expect(m.answers.keys, containsAll(['t_roboh', 't_tidak_makan']));
    expect(await store.getSetting('health:history'), isNull);
  });
}
