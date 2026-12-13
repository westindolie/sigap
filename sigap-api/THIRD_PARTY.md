# Komponen pihak ketiga

SIGAP API tidak memakai library npm (dependensi runtime: 0). Komponen yang dibutuhkan:

| Komponen | Versi | Sumber | Lisensi | Peran |
|---|---|---|---|---|
| Node.js | 22.x | https://nodejs.org | MIT | runtime (fetch, http, node:test) |
| MAGMA API (PVMBG) | v2 | https://vsi.esdm.go.id/data | Data milik PVMBG, dipakai sesuai ketentuan kompetisi | sumber data |
| BMKG gempa dan peringatan dini cuaca | - | https://data.bmkg.go.id, https://cuaca.bmkg.go.id | Data publik BMKG, wajib cantumkan BMKG sebagai sumber | sumber cadangan (kartu pelengkap) |
| Smithsonian/USGS Weekly Volcanic Activity Report | - | https://volcano.si.edu | Boleh disebarkan dengan kredit | catatan konteks per gunung |
| Leaflet (prototipe web) | 1.9.4 | https://leafletjs.com | BSD-2-Clause | peta interaktif di `sigap-preview/vendor/` |
| OpenStreetMap (tile peta) | - | https://www.openstreetmap.org | ODbL, atribusi wajib | gambar peta prototipe |
| OSRM (server publik) | - | https://project-osrm.org | BSD-2-Clause | rute jalan ke penampungan (demo) |
| Vercel (hosting, opsional) | - | https://vercel.com | proprietary | hosting HTTPS. Pengganti open source: `node scripts/server.mjs` di server mana pun |

## Hasil pemindaian kerentanan dependensi

```
$ npm audit --omit=dev
found 0 vulnerabilities
```
(11 Desember 2026, npm 10.9.8, Node 22.23.2)
