# SIGAP: Sistem Informasi Gunung Api untuk Peternak

MAGMA API Hackathon 2026. SIGAP memberi tahu peternak kapan ternak di kandangnya harus
bersiap, dipindahkan, atau ditinggalkan, dihitung dari lokasi kandang dan status resmi PVMBG.

> SIGAP bukan kanal peringatan resmi PVMBG. Selalu ikuti arahan resmi PVMBG, BPBD, dan pemerintah setempat.

## Isi repositori

| Folder / file | Isi |
|---|---|
| `sigap_app/` | Aplikasi Android (Flutter). Lihat `sigap_app/README.md` |
| `sigap-api/` | Proxy backend ke MAGMA API (Node 22, tanpa dependensi). Lihat `sigap-api/README.md` |
| GitHub Releases | APK rilis per arsitektur. Untuk HP modern pakai `arm64-v8a` |
| `THIRD_PARTY.md` | Komponen pihak ketiga dan lisensinya |

## Fitur (versi 1.5.3)

| Fitur | Catatan |
|---|---|
| Keputusan per kandang: AMAN, BERSIAP, PINDAHKAN, TINGGALKAN | Dari level resmi PVMBG, radius rekomendasi, dan KRB. Aturan di `sigap-api/lib/risk.js` |
| Zona KRB dan kerentanan gerakan tanah per kandang, laporan gerakan tanah terdekat | API MAGMA |
| Foto terbaru puncak (CCTV, IRCAM, termal) | API MAGMA, foto terakhir tersimpan untuk luring |
| Checklist tindakan, peta penampungan dan rute, peringatan "Jangan Naik" | Data penampungan masih contoh |
| Tanya SIGAP: chat cek ternak, kandang, pakan dan air, evakuasi, ternak mati atau hilang | Luring, aturan di perangkat, setiap jawaban bersumber [U]/[P]/[R] |
| Notifikasi abu (VONA) dan pengingat cek ulang hari ke-1, 3, 7, 10, 14, 21 | Status dicek saat aplikasi dibuka |
| Sumber tambahan: CAP MAGMA publik, BMKG (gempa, peringatan dini), Smithsonian/USGS | Tidak mengubah status resmi |

## Arsitektur

```
HP (Flutter) --HTTPS--> SIGAP API (https://sigap-api-six.vercel.app) --token--> MAGMA API (PVMBG)
```

Kredensial MAGMA hanya ada di server (ketentuan panitia: request MAGMA dari backend).
APK tidak memuat App ID, Secret Key, ataupun token.

## Menjalankan

- API: `cd sigap-api; npm test; node scripts/server.mjs` (butuh Node >= 22, kredensial lewat `.env`, lihat README API).
- Aplikasi: `cd sigap_app; flutter pub get; flutter test; flutter build apk --release --split-per-abi`.
- Pasang APK: `adb install -r SIGAP-1.5.3-arm64-v8a-release.apk`.

## Demo cepat untuk juri

1. Pengaturan, ketuk "Tentang SIGAP" 7 kali untuk membuka mode simulasi (pita oranye "MODE SIMULASI" tampil di semua layar).
2. Pilih gunung dan level 1-4, lihat keputusan tiap kandang berubah (AMAN, BERSIAP, PINDAHKAN, TINGGALKAN).
3. Buka detail kandang untuk checklist, peta penampungan dan rute, dan layar JANGAN NAIK.
4. Tab "Tanya AI": ketik "rumput kena abu", atau pilih "Ternak" lalu jawab "Ya" pada "roboh" untuk layar Darurat.

Tabel keputusan: lihat `sigap-api/lib/risk.js` (sama dengan `sigap_app/lib/domain/risk_engine.dart`).
Level III dengan radius dan zona sama-sama tidak diketahui menghasilkan BERSIAP (gagal ke arah aman).

## Keterbatasan yang jujur

- Data penampungan adalah contoh, belum dari BPBD.
- Rilis ditandatangani kunci debug (cukup untuk lomba, bukan untuk Play Store).
- Rute memakai server OSRM publik, bisa lambat atau tidak tersedia. Mode offline memakai cache dan `assets/fallback.json`.
