import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_controller.dart';
import 'core/theme.dart';
import 'data/models/geo_extras.dart';
import 'features/detail/detail_screen.dart';
import 'features/geo/camera_screen.dart';
import 'features/geo/ground_screen.dart';
import 'features/tanya_sigap/presentation/tanya_screens.dart';
import 'features/home/home_screen.dart';
import 'features/kandang/add_kandang_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/onboarding/splash_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/shelter_map/shelter_map_screen.dart';
import 'features/warning/warning_screen.dart';
import 'widgets/geo_cards.dart' show CameraArgs;

/// Satu AppController untuk seluruh aplikasi (diisi di main.dart).
final appProvider = Provider<AppController>((ref) => throw UnimplementedError());

/// Layar yang otomatis dibangun ulang saat AppController berubah.
abstract class AppView extends ConsumerWidget {
  const AppView({super.key});
  Widget buildView(BuildContext context, AppController app);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return ListenableBuilder(listenable: app, builder: (c, _) => buildView(c, app));
  }
}

class SigapApp extends ConsumerWidget {
  const SigapApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return MaterialApp(
      title: 'SIGAP',
      debugShowCheckedModeBanner: false,
      navigatorKey: app.navKey,
      theme: buildTheme(),
      initialRoute: '/',
      onGenerateRoute: (s) {
        final arg = s.arguments;
        final Widget page = switch (s.name) {
          '/onboarding' => const OnboardingScreen(),
          '/home' => const HomeScreen(),
          '/add' => const AddKandangScreen(),
          '/detail' => DetailScreen(kandangId: arg as int),
          '/map' => ShelterMapScreen(kandangId: arg as int?),
          '/warning' => WarningScreen(kandangId: arg as int),
          '/settings' => const SettingsScreen(),
          '/camera' => CameraScreen(args: arg as CameraArgs),
          '/ground' => GroundScreen(n: arg as NearGround),
          '/tanya' => TanyaScreen(args: arg is TanyaArgs ? arg : const TanyaArgs()),
          '/tanya-riwayat' => const TanyaHistoryScreen(),
          _ => const SplashScreen(),
        };
        return MaterialPageRoute(builder: (_) => page, settings: s, fullscreenDialog: s.name == '/warning');
      },
      builder: (context, child) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            // Pengaturan "huruf besar".
            data: mq.copyWith(
              textScaler: TextScaler.linear(app.bigText ? 1.2 : 1.0),
              // Selama simulasi, pita oranye menutupi bagian atas: geser konten ke bawahnya.
              padding: app.simActive ? mq.padding.copyWith(top: mq.padding.top + 24) : mq.padding,
            ),
            child: Stack(children: [
              // Android 15 menggambar di belakang tombol navigasi: sisakan ruang bawah untuk semua layar.
              Positioned.fill(
                child: ColoredBox(
                  color: C.krem,
                  child: SafeArea(top: false, left: false, right: false, child: child!),
                ),
              ),
              if (app.simActive) const _SimRibbon(),
              if (app.banner != null) _Banner(app: app),
            ]),
          );
        },
      ),
    );
  }
}

/// Pita oranye di semua layar selama mode simulasi aktif (PRD).
class _SimRibbon extends StatelessWidget {
  const _SimRibbon();
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      child: IgnorePointer(
        child: Container(
          color: C.jingga,
          padding: EdgeInsets.only(top: top + 2, bottom: 4),
          alignment: Alignment.center,
          child: const Text('MODE SIMULASI · bukan status resmi',
              style: TextStyle(
                  fontFamily: 'Lexend',
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none)),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  final AppController app;
  const _Banner({required this.app});
  @override
  Widget build(BuildContext context) {
    final b = app.banner!;
    final top = MediaQuery.of(context).padding.top + (app.simActive ? 26 : 8);
    return Positioned(
      left: 12,
      right: 12,
      top: top,
      child: Material(
        color: Colors.white,
        elevation: 8,
        shadowColor: const Color(0x554A1A12),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            app.dismissBanner();
            app.openDetail(b.kandangId);
          },
          child: Container(
            decoration: const BoxDecoration(border: Border(left: BorderSide(color: C.bata, width: 6))),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('SIGAP · sekarang',
                  style: TextStyle(fontSize: 13, color: C.bata, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(b.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.teks)),
              const SizedBox(height: 2),
              Text(b.body, style: const TextStyle(fontSize: 15, color: C.teks)),
            ]),
          ),
        ),
      ),
    );
  }
}
