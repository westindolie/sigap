import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sigap_app/app.dart';
import 'package:sigap_app/app_controller.dart';
import 'package:sigap_app/core/api_client.dart';
import 'package:sigap_app/core/db.dart';
import 'package:sigap_app/core/theme.dart';
import 'package:sigap_app/data/kandang_repository.dart';
import 'package:sigap_app/data/magma_repository.dart';
import 'package:sigap_app/data/models/kandang.dart';
import 'package:sigap_app/data/models/kandang_status.dart';
import 'package:sigap_app/features/tanya_sigap/presentation/tanya_screens.dart';
import 'package:sigap_app/services/location_service.dart';
import 'package:sigap_app/services/notification_service.dart';

/// Uji tampilan: layar chat di ukuran HP uji (1080x2400, 2.75x), huruf normal dan besar.
void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));

  Future<AppController> makeApp({bool big = false}) async {
    final store = MemoryStore();
    final app = AppController(
      store: store,
      kandangRepo: KandangRepository(store),
      magma: MagmaRepository(ApiClient(baseUrl: 'http://127.0.0.1:1')),
      notif: NotificationService(),
      location: LocationService(),
    );
    await app.init();
    await app.addKandang(
      nama: 'Pak Darman',
      lat: -7.587,
      lng: 110.442,
      ternak: const [Ternak('sapi', 6)],
      status: KandangStatus(
        volcanoCode: 'MER',
        volcanoName: 'Merapi',
        volcanoLat: -7.542,
        volcanoLng: 110.442,
        officialLevel: 2,
        distanceKm: 5,
        radiusKm: 7,
        inRadius: true,
        inZone: true,
        fetchedAt: DateTime.utc(2026, 12, 11),
      ),
    );
    if (big) await app.setBigText(true);
    await app.tanya.rules(); // aset dimuat dengan async sungguhan, bukan jam palsu tes
    return app;
  }

  Widget host(AppController app, Widget home) => ProviderScope(
        overrides: [appProvider.overrideWithValue(app)],
        child: MaterialApp(
          theme: buildTheme(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(app.bigText ? 1.2 : 1.0)),
            child: child!,
          ),
          onGenerateRoute: (s) => MaterialPageRoute(
            builder: (_) => switch (s.name) {
              '/tanya-riwayat' => const TanyaHistoryScreen(),
              _ => home,
            },
          ),
        ),
      );

  Future<void> settle(WidgetTester t, {Finder? until}) async {
    for (var i = 0; i < (until == null ? 12 : 100); i++) {
      if (until != null && i > 3 && until.evaluate().isNotEmpty) break;
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapText(WidgetTester t, String text) async {
    final f = find.text(text);
    if (f.evaluate().isEmpty) {
      // Daftar layar teratas (bukan Scrollable milik kolom ketik).
      final list = find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first;
      await t.scrollUntilVisible(f, 200, scrollable: list);
    }
    expect(f, findsWidgets, reason: 'tombol "$text" tidak ditemukan');
    await t.ensureVisible(f.last);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(f.last);
    await settle(t);
  }

  for (final big in [false, true]) {
    testWidgets('chat: topik, pertanyaan, kartu hasil, Darurat, panduan (huruf besar: $big)', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
      final app = (await t.runAsync(() => makeApp(big: big)))!;
      await t.pumpWidget(host(app, const TanyaScreen()));
      await settle(t, until: find.text('Tanya SIGAP'));

      expect(find.text('Tanya SIGAP'), findsOneWidget);
      expect(find.text('Darurat'), findsOneWidget);
      for (final l in ['Ternak', 'Kandang', 'Pakan dan air', 'Evakuasi']) {
        expect(find.text(l), findsWidgets);
      }

      await tapText(t, 'Pakan dan air');
      expect(find.text('1 dari 5'), findsOneWidget);
      await tapText(t, 'Tidak');
      expect(find.text('2 dari 5'), findsOneWidget);
      await tapText(t, 'Ya');
      for (var i = 0; i < 3; i++) {
        await tapText(t, 'Tidak');
      }
      // Kartu hasil digulir ke judul statusnya: alasan langsung terbaca.
      expect(find.textContaining('Karena:').hitTestable(), findsOneWidget);
      expect(find.text('Hubungi petugas'), findsOneWidget);
      expect(find.textContaining('bukan diagnosis'), findsWidgets);
      expect(find.textContaining('Sumber:'), findsWidgets);

      await tapText(t, 'Lihat panduan');
      expect(find.text('Air minum bersih'), findsOneWidget);
      await tapText(t, 'Sudah saya lakukan');
      expect(find.text('Sudah saya lakukan'), findsNothing);

      await tapText(t, 'Darurat');
      expect(find.text('Telepon petugas sekarang'), findsOneWidget);
      expect(find.text('WhatsApp'), findsOneWidget);
      await tapText(t, 'Kembali ke chat');

      // Teks bebas berisi kata bahaya langsung membuka layar Darurat.
      await t.enterText(find.byType(TextField), 'sapi saya kejang');
      await t.tap(find.byTooltip('Kirim'));
      await settle(t);
      expect(find.text('Telepon petugas sekarang'), findsOneWidget);
      await tapText(t, 'Kembali ke chat');

      expect(t.takeException(), isNull);
    });

    testWidgets('riwayat cek (huruf besar: $big)', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.75;
      addTearDown(t.view.reset);
      final app = (await t.runAsync(() => makeApp(big: big)))!;
      await t.pumpWidget(host(app, const TanyaHistoryScreen()));
      await settle(t, until: find.textContaining('Belum ada hasil cek'));
      expect(find.textContaining('Belum ada hasil cek'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
