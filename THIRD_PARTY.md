# Komponen pihak ketiga SIGAP

Dua bagian: aplikasi Android (Flutter) dan SIGAP API (lihat juga `sigap-api/THIRD_PARTY.md`).

## Aplikasi Android (`sigap_app`)

| Komponen | Versi | Lisensi | Peran |
|---|---|---|---|
| Flutter SDK / Dart | 3.x / ^3.14.3 | BSD-3-Clause | kerangka aplikasi |
| flutter_riverpod | 3.5.0 | MIT | state management |
| dio | 5.11.1 | MIT | klien HTTP ke SIGAP API |
| sqflite | 2.4.6 | BSD-2-Clause | database lokal (kandang, cache, checklist) |
| path | 1.9.1 | BSD-3-Clause | utilitas path |
| flutter_map | 8.4.0 | BSD-3-Clause | peta |
| latlong2 | 0.10.1 | Apache-2.0 | koordinat dan jarak |
| geolocator | 14.2.0 | MIT | GPS |
| flutter_local_notifications | 23.0.4 | BSD-3-Clause | notifikasi |
| timezone | 0.11.2 | BSD-2-Clause | jadwal pengingat cek ulang |
| url_launcher | 6.3.3 | BSD-3-Clause | membuka Google Maps / telepon |
| intl | 0.20.3 | BSD-3-Clause | format tanggal |
| Font Lexend (4 bobot) | - | SIL OFL 1.1 | tipografi |
| OpenStreetMap (tile) | - | ODbL, atribusi wajib (tampil di peta) | gambar peta |
| OSRM server publik | - | BSD-2-Clause | rute jalan ke penampungan |
| BMKG (data.bmkg.go.id) | autogempa | data BMKG, wajib mencantumkan BMKG sebagai sumber (tampil di kartu) | kartu gempa terbaru, pelengkap saja |
| MAGMA Indonesia (PVMBG) | API v2 | data milik PVMBG, dipakai sesuai ketentuan kompetisi | sumber status gunung api |

Dependensi transitif tercatat lengkap di `sigap_app/pubspec.lock`. Daftar lisensi lengkap
juga tersedia di aplikasi (Pengaturan, Komponen open source).

Catatan: `sigap_app/assets/shelters.json` adalah DATA CONTOH penampungan, bukan data resmi BPBD.

## SIGAP API (`sigap-api`)

Tanpa dependensi npm runtime. Node.js 22 (MIT). Rincian di `sigap-api/THIRD_PARTY.md`.

### Hosting proprietary: Vercel

- Alasan dipilih: gratis untuk skala lomba, HTTPS otomatis, dan bisa diakses juri tanpa memasang apa pun.
- Alternatif open source: `node sigap-api/scripts/server.mjs` di server Linux mana pun (Node 22, di belakang Caddy atau Nginx), atau PaaS open source seperti Coolify / Dokku. Kode tidak memakai API khusus Vercel selain satu berkas pembungkus `api/index.js`.

## Foto gunung (sigap_app/assets/foto)

Sumber: Wikimedia Commons. Foto diperkecil dan dipotong saat ditampilkan.

- `splash.jpg`: "Merapi Volcano during sunrise 2019" oleh Desember01, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Merapi_Volcano_during_sunrise_2019.jpg
- `onboarding.jpg`: "Gunung Merapi - Sawah - Perumahan" oleh Petra Farohmawati, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Gunung_Merapi_-_Sawah_-_Perumahan.jpg
- `merapi.jpg`: "Merapi dari Bukit Klangon tahun 2024" oleh Kennf1, CC BY 4.0. https://commons.wikimedia.org/wiki/File:Merapi_dari_Bukit_Klangon_tahun_2024.jpg
- `semeru.jpg`: "Puncak Mahameru, Kalimati, Gunung Semeru, Malang, Jawa Timur, 13092015" oleh Eko Raharjo, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Puncak_Mahameru,_Kalimati,_Gunung_Semeru,_Malang,_Jawa_Timur,_13092015.jpg
- `bromo.jpg`: "Bromo and Semeru volcanoes, Java, Indonesia, 20220820 0758 9553" oleh Jakub Hałun, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Bromo_and_Semeru_volcanoes,_Java,_Indonesia,_20220820_0758_9553.jpg
- `sinabung.jpg`: "Mount Sinabung 2017 (33117536845)" oleh Pavel Kirillov from St.Petersburg, Russia, CC BY-SA 2.0. https://commons.wikimedia.org/wiki/File:Mount_Sinabung_2017_(33117536845).jpg
- `agung.jpg`: "Gunung Agung 1" oleh Slleong, CC0. https://commons.wikimedia.org/wiki/File:Gunung_Agung_1.jpg
- `anak_krakatau.jpg`: "Anak Krakatau-2" oleh Lord Mountbatten, CC BY-SA 3.0. https://commons.wikimedia.org/wiki/File:Anak_Krakatau-2.JPG
- `rinjani.jpg`: "Gunung Rinjani dari Jalur Sembalun" oleh Giovari max, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Gunung_Rinjani_dari_Jalur_Sembalun.jpg
- `kelud.jpg`: "Gunung Kelud, Kediri" oleh Lutfi adn, CC BY-SA 4.0. https://commons.wikimedia.org/wiki/File:Gunung_Kelud,_Kediri.jpg
