import 'risk_engine.dart' show Decision;

/// Checklist tindakan per level (konten statis PRD).
/// Perlu divalidasi penyuluh peternakan atau BPBD sebelum dipakai luas.
const checklist = <int, List<String>>{
  1: [
    'Catat jumlah ternak',
    'Simpan nomor darurat (menu Kontak di Beranda)',
    'Kenali lokasi penampungan',
  ],
  2: [
    'Siapkan stok pakan kering untuk 7 hari',
    'Cek kendaraan angkut ternak',
    'Tandai ternak dengan kalung atau cat',
    'Simpan lokasi penampungan terdekat',
  ],
  3: [
    'Pindahkan ternak ke penampungan di luar zona bahaya',
    'Tutup sumber air terbuka',
    'Bawa pakan kering dan air bersih',
    'Kabari penyuluh atau aparat desa',
  ],
  4: [
    'Tinggalkan area sekarang',
    'Jangan kembali ke kandang di dalam radius dengan alasan apa pun',
    'Menuju penampungan atau pengungsian resmi',
    'Ikuti arahan BPBD setempat',
  ],
};

/// Penjelasan singkat tiap keputusan.
const decisionText = {
  'AMAN': 'Tidak ada tindakan mendesak. Tetap pantau status gunung.',
  'BERSIAP': 'Siapkan ternak dan perlengkapan evakuasi.',
  'PINDAHKAN': 'Pindahkan ternak hari ini ke penampungan di luar zona bahaya.',
  'TINGGALKAN': 'Tinggalkan area. Jangan kembali ke kandang dengan alasan apa pun.',
};

/// Daftar checklist yang dipakai mengikuti KEPUTUSAN kandang (bukan level gunung),
/// supaya langkah yang tampil selalu cocok dengan lencana keputusannya.
int checklistLevelFor(Decision d) => switch (d) {
      Decision.aman => 1,
      Decision.bersiap => 2,
      Decision.pindahkan => 3,
      Decision.tinggalkan => 4,
    };
