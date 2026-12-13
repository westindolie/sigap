import 'package:flutter_test/flutter_test.dart';
import 'package:sigap_app/app_controller.dart';
import 'package:sigap_app/core/api_client.dart';
import 'package:sigap_app/core/db.dart';
import 'package:sigap_app/data/kandang_repository.dart';
import 'package:sigap_app/data/magma_repository.dart';
import 'package:sigap_app/data/models/kandang.dart';
import 'package:sigap_app/data/models/kandang_status.dart';
import 'package:sigap_app/domain/risk_engine.dart';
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

/// Repo palsu: level bisa diatur, atau server "mati".
class FakeMagma extends MagmaRepository {
  int level = 2;
  bool down = false;
  FakeMagma() : super(ApiClient(baseUrl: 'http://127.0.0.1:1'));

  @override
  Future<StatusLookup> lookup(double lat, double lng) async =>
      down ? const StatusLookup(offline: true, problem: 'Server tidak terjangkau') : StatusLookup(status: merapi(level));
}

class SpyNotif extends NotificationService {
  final shown = <Decision>[];
  @override
  Future<void> showDecision(Kandang k, RiskResult r) async => shown.add(r.decision);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MemoryStore store;
  late FakeMagma magma;
  late SpyNotif notif;
  late AppController app;

  setUp(() async {
    store = MemoryStore();
    magma = FakeMagma();
    notif = SpyNotif();
    app = AppController(
      store: store,
      kandangRepo: KandangRepository(store),
      magma: magma,
      notif: notif,
      location: LocationService(),
    );
    await app.init();
    await app.addKandang(
      nama: 'Kandang Pak Darman',
      lat: -7.587,
      lng: 110.442,
      ternak: const [Ternak('sapi', 6), Ternak('kambing', 10)],
      status: merapi(2),
    );
  });

  test('kandang tersimpan dengan keputusan awal', () {
    expect(app.kandang.single.totalTernak, 16);
    expect(app.result(app.kandang.single.id)!.decision, Decision.bersiap);
    expect(app.kandang.single.lastDecision, 'BERSIAP');
  });

  test('jumlah ternak 0 ditolak', () async {
    expect(
      () => app.addKandang(nama: 'X', lat: -7.6, lng: 110.4, ternak: const [Ternak('sapi', 0)]),
      throwsArgumentError,
    );
  });

  test('notifikasi hanya saat keputusan makin berat', () async {
    await app.refresh(); // tetap BERSIAP
    expect(notif.shown, isEmpty);
    magma.level = 3;
    await app.refresh(); // BERSIAP -> PINDAHKAN
    expect(notif.shown, [Decision.pindahkan]);
    expect(app.banner, isNotNull);
    magma.level = 2;
    await app.refresh(); // turun: tidak ada notifikasi
    expect(notif.shown, [Decision.pindahkan]);
  });

  test('server mati: pakai cache, tandai offline', () async {
    magma.down = true;
    await app.refresh();
    final id = app.kandang.single.id;
    expect(app.result(id)!.decision, Decision.bersiap);
    expect(app.offline, contains(id));
    expect(app.error, isNotNull);
  });

  test('simulasi menaikkan level, ditandai, lalu bisa dimatikan', () async {
    await app.setSim('MER', 3);
    final id = app.kandang.single.id;
    expect(app.result(id)!.isSimulated, true);
    expect(app.result(id)!.decision, Decision.pindahkan);
    expect(notif.shown, [Decision.pindahkan]);
    await app.clearSim();
    expect(app.result(id)!.isSimulated, false);
    expect(app.result(id)!.level, 2);
  });

  test('checklist tersimpan per kandang per level', () async {
    final id = app.kandang.single.id;
    await app.toggleCheck(id, 2, 0);
    expect(await store.checklistDone(id), {'2.0'});
    await app.toggleCheck(id, 2, 0);
    expect(await store.checklistDone(id), isEmpty);
  });

  test('penampungan di luar radius didahulukan', () async {
    final list = await app.sheltersFor(app.kandang.single);
    expect(list, isNotEmpty);
    final firstOut = list.indexWhere((s) => s.outsideRadius);
    final firstIn = list.indexWhere((s) => !s.outsideRadius);
    if (firstIn >= 0 && firstOut >= 0) expect(firstOut < firstIn, true);
  });

  test('penampungan yang terlalu jauh tidak disarankan', () async {
    final jauh = Kandang(id: 99, nama: 'Jauh', lat: -8.108, lng: 112.922, dibuatPada: DateTime.utc(2026));
    expect(await app.sheltersFor(jauh), isEmpty);
  });
}
