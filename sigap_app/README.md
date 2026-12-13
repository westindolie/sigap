# SIGAP: Sistem Informasi Gunung Api untuk Peternak (aplikasi Android)

Aplikasi Flutter untuk MAGMA API Hackathon 2026. Memberi tahu peternak kapan ternak harus
dipindahkan dari zona bahaya gunung api, dihitung dari **lokasi kandang**, berdasarkan status
resmi PVMBG dari MAGMA API.

> SIGAP bukan kanal peringatan resmi PVMBG. Selalu ikuti arahan resmi PVMBG, BPBD, dan pemerintah setempat.

## Arsitektur singkat

```
HP (Flutter)  --HTTPS-->  SIGAP API (proxy, ../sigap-api)  --token-->  MAGMA API (vsi.esdm.go.id)
   |  sqflite: kandang, ternak, cache status, checklist
   |  assets/fallback.json: salinan data MAGMA untuk saat server tidak terjangkau
   '- mesin aturan (lib/domain/risk_engine.dart) -> beranda, notifikasi, "Jangan Naik"
```

- APK **tidak** menyimpan App ID, Secret Key, atau token MAGMA. Hanya alamat SIGAP API.
- Data kandang hanya di HP. Yang dikirim ke server hanya koordinat kandang (dibulatkan ~110 m).

## Fitur (sesuai PRD)

| Prioritas | Fitur | Lokasi kode |
|---|---|---|
| P0 | Daftar kandang (peta / GPS, jenis & jumlah ternak) | `features/kandang/` |
| P0 | Status per kandang (level, jarak, di dalam/luar radius) | `features/home/` |
| P0 | Rencana tindakan per level (checklist tersimpan per kandang) | `features/detail/`, `domain/checklist.dart` |
| P0 | Notifikasi hanya saat keputusan makin berat | `app_controller.dart`, `services/notification_service.dart` |
| P0 | Peta penampungan + rute (OSRM) | `features/shelter_map/`, `assets/shelters.json` (data contoh) |
| P1 | Peringatan "Jangan Naik" (GPS, mendekat > 200 m) | `features/warning/`, `app_controller.dart` |
| P1 | Panduan hujan abu (VONA) | `features/detail/detail_screen.dart` |
| P1 | Mode offline (cache + data cadangan) | `core/db.dart`, `data/magma_repository.dart` |
| P1 | Tanya SIGAP (chat cek kondisi ternak, Gemini saat daring, luring tetap jalan) | `features/tanya_sigap/`, `assets/ai/` |

Mode simulasi: Pengaturan, ketuk "Tentang SIGAP" 7 kali, pilih gunung dan level.
Semua layar menampilkan pita oranye "MODE SIMULASI" selama aktif.

## Menjalankan

```bash
flutter pub get
flutter test
flutter run                                  # HP Android tersambung
flutter build apk --release --split-per-abi  # APK per arsitektur (< 40 MB)
```

Ganti alamat API: `--dart-define=SIGAP_API_URL=https://alamat-server-anda`.

Perbarui data cadangan sebelum build: `python tool/build_fallback.py`.

## Catatan

- Data penampungan di `assets/shelters.json` adalah **data contoh** (tidak ada di MAGMA API),
  wajib diganti data resmi dinas peternakan atau BPBD.
- Checklist perlu divalidasi penyuluh peternakan atau BPBD.
- Pengecekan status terjadi saat aplikasi dibuka dan saat tombol muat ulang ditekan.
  Pengecekan latar (workmanager) masuk rencana berikutnya, sesuai PRD.
