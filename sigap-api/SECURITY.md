# Keamanan

- **Kredensial**: App ID, Secret Key, dan token MAGMA hanya ada di environment variable server
  (`.env` lokal yang di-gitignore, atau env var Vercel). Tidak ada di kode, repositori, log, maupun aplikasi Android.
  Contoh konfigurasi: `.env.example`.
- **Login**: maksimal 1x per jam. Token dipakai ulang sampai kedaluwarsa.
- **Log**: hanya pesan error singkat. URL login (berisi secret) dan header Authorization tidak pernah dicatat.
- **Input**: semua parameter divalidasi (rentang koordinat Indonesia, kode gunung 3 huruf, angka bulat terbatas).
  Tidak ada fitur unggah berkas dan tidak ada endpoint admin.
- **Bukan open relay**: hanya rute di README yang dilayani; path MAGMA tidak bisa dipanggil bebas lewat proxy.
- **Rate limit**: 60 request/menit per IP ke proxy, plus cache supaya beban ke MAGMA kecil.
- **HTTPS**: deploy daring wajib lewat HTTPS (Vercel otomatis, HSTS aktif).
- **Akurasi**: level gunung selalu dari MAGMA apa adanya. Mode simulasi ditandai `is_simulated` dan tidak di-cache.
  Setiap respons memuat sumber, waktu pengambilan, status stale, dan disclaimer.

Jika kredensial terbuka ke publik: laporkan ke panitia lewat kanal resmi, minta kredensial pengganti,
ganti env var, lalu `npm run login -- --force` setelah lewat 1 jam dari login terakhir.

## Pemakaian asisten AI
- **Claude Code (Anthropic)**: membaca dokumentasi MAGMA API dan aturan kompetisi, merancang arsitektur proxy,
  menulis kode `lib/`, `api/`, `scripts/`, unit test, dan dokumentasi ini. Semua kode ditinjau dan diuji tim.
