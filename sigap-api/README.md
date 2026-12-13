# SIGAP API

Backend proxy untuk aplikasi **SIGAP** (peringatan dini dan evakuasi ternak, MAGMA API Hackathon 2026).
Server ini memegang kredensial MAGMA, login seperlunya, menyimpan cache, lalu menyajikan endpoint
ringkas untuk aplikasi Android. **Aplikasi Android tidak pernah menyimpan App ID, Secret Key, maupun token.**

Sumber data: **MAGMA Indonesia, PVMBG**. SIGAP bukan kanal peringatan resmi PVMBG.

## Kenapa ada server
Ketentuan Teknis dan Keamanan panitia: login dan semua request ke MAGMA wajib dari backend, Secret Key
dan token disimpan sebagai environment variable di server, klien mobile wajib lewat server milik tim.

## Menjalankan lokal
Butuh Node.js 22+. Tanpa dependensi npm.

```bash
cp .env.example .env        # isi MAGMA_APP_ID dan MAGMA_SECRET_KEY
npm run login               # login SEKALI, token disimpan ke .env (dibatasi 1x/jam)
npm run dev                 # http://localhost:8797/api/health
npm test                    # unit test (node:test)
```

Base URL MAGMA: `https://vsi.esdm.go.id/data` (dicek 11 Des 2026).

## Deploy (Vercel atau server Node mana pun)
- Vercel: `api/index.js` + `vercel.json`. Isi env var `MAGMA_BASE_URL`, `MAGMA_APP_ID`, `MAGMA_SECRET_KEY`,
  `MAGMA_TOKEN`, `MAGMA_TOKEN_EXPIRES_AT` di dashboard/CLI Vercel, bukan di file.
  Opsional untuk Tanya AI daring: `GEMINI_API_KEY` (dan `GEMINI_MODEL`, bawaan `gemini-flash-latest`).
- Produksi: https://sigap-api-six.vercel.app (Vercel, framework null; server.mjs sengaja di scripts/ supaya Vercel tidak salah deteksi)
- Pengganti open source: `node scripts/server.mjs` di VPS/Docker mana pun (pakai reverse proxy HTTPS).

## Kontrak endpoint untuk aplikasi
Semua `GET`, kecuali `POST /api/tanya` (Tanya AI daring: `{q, points, context}` -> `{answer, sources}`, 10 permintaan per menit per IP). Semua respons berbentuk:

```json
{
  "data": { },
  "meta": {
    "source": "MAGMA Indonesia, PVMBG",
    "disclaimer": "SIGAP bukan kanal peringatan resmi PVMBG. ...",
    "fetched_at": "2026-12-11T13:03:07.435Z",
    "cache_age_s": 11,
    "stale": false,
    "issued_at": "2026-12-11"
  }
}
```

`stale: true` berarti MAGMA sedang tidak bisa dihubungi dan data yang dikirim adalah data lama.
Aplikasi **wajib** menampilkan `fetched_at` dan tidak boleh menyebut data stale sebagai data terkini.

| Endpoint | Isi | Cache server |
|---|---|---|
| `/api/health` | status server, ada/tidaknya token (nilai token tidak pernah dikirim) | - |
| `/api/volcanoes` | semua gunung api: `code, name, lat, lng, level (1-4), level_label, level_since, has_vona` | 15 menit |
| `/api/volcanoes/{CODE}/report` | laporan VAR terbaru: `recommendation` (teks resmi), `radius_km`, `sector_max_km`, `danger_distance_km`, `report_date`, `url` | 1 jam |
| `/api/volcanoes/{CODE}/vona?days=7` | VONA terbaru (maks 15): `color_code`, `ash_height_asl_m`, `ash_direction`, `issued_utc`. Jika `/api/v2` gagal: dari feed CAP publik MAGMA (cadangan no. 1-2), item diberi `source` dan `meta.fallback` | 1 jam |
| `/api/zone?lat=&lng=` | apakah titik ada di KRB gunung api (`in_volcano_zone`, `volcano_zone.krb_level`), plus gerakan tanah/gempa/tsunami | 30 hari per titik |
| `/api/nearest?lat=&lng=&max_km=30&limit=3` | gunung terdekat + `distance_km` | dari `/volcanoes` |
| `/api/quakes/latest[?lat=&lng=]` | gempa terbaru **BMKG** (sumber cadangan): `magnitude, depth_km, region, felt, time, distance_km`. `meta.source` = BMKG. Tidak dipakai untuk keputusan | 5 menit |
| `/api/quakes/recent?lat=&lng=&max_km=150` | gempa M5+ dan gempa dirasakan **BMKG** di sekitar titik (cadangan no. 5-6) | 15 menit |
| `/api/warnings?lat=&lng=` | peringatan dini cuaca **BMKG** yang poligon wilayahnya memuat titik (cadangan no. 8). Poligon tidak dikirim | 15 menit |
| `/api/volcanoes/{CODE}/weekly` | laporan mingguan **Smithsonian/USGS** untuk gunung itu, bahasa Inggris, catatan konteks saja (cadangan no. 11) | 24 jam |
| `/api/status?lat=&lng=[&simulate_level=1-4]` | **satu panggilan untuk kartu kandang**: gunung terdekat, level resmi, jarak, radius, zona, laporan, `decision` | gabungan |

Validasi: `lat` -11.5 s.d. 6.5, `lng` 94.5 s.d. 141.5, kode gunung 3 huruf. Salah = HTTP 400.
Rate limit proxy: 60 request/menit per IP (bisa diatur `RATE_LIMIT_PER_MIN`).
Koordinat kandang dibulatkan ke 3 desimal (~110 m) sebelum dikirim ke MAGMA.

### `/api/status`: keputusan per kandang
`decision` mengikuti tabel keputusan PRD: `AMAN`, `BERSIAP`, `PINDAHKAN`, `TINGGALKAN`
(`decision_severity` 0-3, untuk notifikasi "hanya jika makin berat").

- `level` / `official_level`: level resmi MAGMA, tidak pernah diubah.
- `in_radius`: `distance_km <= danger_distance_km`. `null` jika rekomendasi tidak memuat angka jarak
  (diperlakukan "tidak" sesuai PRD).
- `danger_distance_km` = angka terbesar dari "radius X km" dan "sejauh maksimal X km" di teks
  rekomendasi resmi. Alasannya: rekomendasi Merapi 11 Des 2026 menyebut radius 3 km dari puncak,
  tetapi bahaya awan panas sampai 7 km di alur sungai tertentu. Mengambil angka terbesar berarti
  lebih banyak kandang diperingatkan, bukan lebih sedikit. Teks resmi tetap dikirim utuh
  (`report.recommendation`) dan wajib ditampilkan.
- `simulate_level`: mode simulasi untuk demo. Level ditimpa hanya di respons ini,
  `is_simulated: true`, `meta.simulation_notice`, dan tidak di-cache. App wajib menampilkan pita "MODE SIMULASI".

Contoh (kandang 5 km selatan Merapi, data asli 11 Des 2026):

```json
{ "level": 3, "level_label": "Level III (Siaga)", "distance_km": 5, "radius_km": 7,
  "in_radius": true, "in_volcano_zone": true, "decision": "PINDAHKAN", "is_simulated": false }
```

Contoh respons mentah MAGMA ada di `samples/`.

## Aturan pemakaian MAGMA yang dijaga kode ini
- Login maks 1x/jam: token dipakai ulang dari env; login ulang hanya jika 401, dikunci 1 jam, `Retry-After` dihormati.
- `/api/v2`: 60 request/menit dan 5.000/hari per kredensial. Dengan cache di atas, pemakaian normal jauh di bawahnya.
- Tidak ada polling < 3 detik. Hanya endpoint yang tercantum di dokumentasi resmi yang dipanggil.
- Catatan: `vona/filter` menolak `end_date` = hari ini (HTTP 422), jadi parameter itu tidak dikirim.

## Struktur
```
api/index.js           fungsi Vercel
scripts/server.mjs             server lokal / self-host
lib/app.js             router + rate limit
lib/magma.js           klien MAGMA (token, retry 401 sekali, 429)
lib/service.js         panggilan + cache + pemetaan data
lib/cache.js           cache in-memory, data lama ditandai stale
lib/geo.js             haversine, pembaca radius
lib/risk.js            tabel keputusan
lib/validate.js        validasi input
scripts/login-once.mjs login sekali, simpan token ke .env
test/                  unit test
```

Lihat juga `SECURITY.md` dan `THIRD_PARTY.md`.
