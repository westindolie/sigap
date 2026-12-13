/// Konfigurasi aplikasi. Tidak ada kredensial MAGMA di sini: semua panggilan MAGMA
/// lewat SIGAP API (proxy) yang memegang App ID, Secret Key, dan token di server.
class Config {
  /// Alamat SIGAP API. Ganti saat build: --dart-define=SIGAP_API_URL=https://...
  static const apiUrl = String.fromEnvironment(
    'SIGAP_API_URL',
    defaultValue: 'https://sigap-api-six.vercel.app',
  );

  /// Gunung lebih jauh dari ini diabaikan (PRD: 30 km).
  static const maxVolcanoKm = 30.0;

  /// "Jangan Naik": pengguna mendekat lebih dari 200 m ke kandang berbahaya.
  static const warnApproachKm = 0.2;

  /// Pemantauan posisi tiap 50 m.
  static const gpsDistanceFilterM = 50;

  /// Batas wilayah yang diterima endpoint my-location.
  static const minLat = -11.5, maxLat = 6.5, minLng = 94.5, maxLng = 141.5;

  static const appVersion = '1.6.0';

  /// Gerakan tanah: laporan dianggap "dekat" jika <= 25 km dari kandang dan terbit <= 30 hari.
  static const groundNearKm = 25.0;
  static const groundMaxDays = 30;

  /// Daftar laporan gerakan tanah diambil ulang paling cepat tiap 1 jam.
  static const groundRefreshMin = 60;

  /// Foto kamera dianggap basi setelah 60 menit; muat ulang dibatasi sekali per 30 detik.
  static const cameraStaleMin = 60;
  static const cameraReloadSec = 30;

  static bool inIndonesia(double lat, double lng) =>
      lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
}
