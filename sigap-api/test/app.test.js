import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createApp } from '../lib/app.js';
import { createMagmaClient } from '../lib/magma.js';

const sample = (n) => JSON.parse(fs.readFileSync(new URL(`../samples/${n}.json`, import.meta.url), 'utf8'));
const SECRET = 'rahasia-jangan-bocor';
const TOKEN = 'token-uji-123';

function jsonRes(status, body, headers = {}) {
  return new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...headers } });
}

/** fetch palsu: catat semua panggilan, jawab dari samples. */
function fakeFetch({ failAll = false, unauthorizedOnce = false } = {}) {
  const calls = [];
  let sent401 = false;
  const fn = async (url, opts = {}) => {
    const u = new URL(url);
    calls.push({ path: u.pathname, method: opts.method ?? 'GET', auth: opts.headers?.Authorization });
    if (failAll) throw new Error('network down');
    if (u.pathname.endsWith('/api/login/stakeholder')) {
      return jsonRes(200, { token: 'token-baru', type: 'Bearer', days_remaining: 2, expired_at: '2026-12-13 00:00:00' });
    }
    if (unauthorizedOnce && !sent401 && u.pathname.includes('/api/v2/')) {
      sent401 = true;
      return jsonRes(401, { message: 'Unauthenticated' });
    }
    if (u.pathname.endsWith('/api/v2/volcano/list')) return jsonRes(200, sample('volcano-list'));
    if (u.pathname.endsWith('/api/v2/volcano/var/MER')) return jsonRes(200, sample('var-MER'));
    if (u.pathname.endsWith('/api/v2/volcano/vona/filter')) return jsonRes(200, sample('vona-filter-SMR'));
    if (u.pathname.endsWith('/api/public/geohazard/my-location')) return jsonRes(200, sample('my-location-merapi'));
    if (u.pathname.endsWith('/api/v2/volcano/visual')) {
      return jsonRes(200, u.searchParams.get('volcano_code') === 'SMR' ? sample('visual-SMR') : sample('visual-MER'));
    }
    if (u.pathname.includes('/api/v2/volcano/visual/') && u.pathname.endsWith('/detail')) return jsonRes(200, sample('visual-detail'));
    if (u.pathname.endsWith('/api/v2/ground-movement')) return jsonRes(200, sample('ground-movement'));
    if (u.pathname.includes('/api/v2/ground-movement/')) return jsonRes(200, sample('gm-detail'));
    return jsonRes(404, { message: 'not found' });
  };
  fn.calls = calls;
  return fn;
}

function env(extra = {}) {
  return {
    MAGMA_BASE_URL: 'https://magma.test/data',
    MAGMA_APP_ID: 'app-uji',
    MAGMA_SECRET_KEY: SECRET,
    MAGMA_TOKEN: TOKEN,
    RATE_LIMIT_PER_MIN: '1000',
    ...extra,
  };
}

async function call(app, path) {
  const headers = {};
  let body = '';
  const res = {
    statusCode: 200,
    setHeader: (k, v) => (headers[k.toLowerCase()] = v),
    end: (b = '') => (body = b),
  };
  await app.handle({ method: 'GET', url: path, headers: {}, socket: { remoteAddress: '1.2.3.4' } }, res);
  return { status: res.statusCode, headers, raw: body, json: body ? JSON.parse(body) : null };
}

test('volcanoes: pakai token dari env, tanpa login, atribusi lengkap', async () => {
  const f = fakeFetch();
  const app = createApp({ env: env(), fetchImpl: f });
  const r = await call(app, '/api/volcanoes');
  assert.equal(r.status, 200);
  assert.equal(f.calls.filter((c) => c.path.includes('login')).length, 0);
  assert.equal(f.calls[0].auth, `Bearer ${TOKEN}`);
  assert.equal(r.json.meta.source, 'MAGMA Indonesia, PVMBG');
  assert.match(r.json.meta.disclaimer, /bukan kanal peringatan resmi PVMBG/);
  assert.equal(r.json.meta.stale, false);
  const mer = r.json.data.find((v) => v.code === 'MER');
  assert.equal(mer.level, 3);
  assert.equal(mer.level_label, 'Level III (Siaga)');
  assert.match(r.headers['cache-control'], /s-maxage=/);
});

test('cache: panggilan kedua tidak menyentuh MAGMA', async () => {
  const f = fakeFetch();
  const app = createApp({ env: env(), fetchImpl: f });
  await call(app, '/api/volcanoes');
  await call(app, '/api/volcanoes');
  await call(app, '/api/nearest?lat=-7.58&lng=110.44');
  assert.equal(f.calls.length, 1);
});

test('cache kedaluwarsa + MAGMA mati -> data lama ditandai stale', async () => {
  let t = 1_000_000;
  let down = false;
  const ok = fakeFetch();
  const f = async (...a) => {
    if (down) throw new Error('down');
    return ok(...a);
  };
  const app = createApp({ env: env(), fetchImpl: f, now: () => t });
  await call(app, '/api/volcanoes');
  t += 16 * 60 * 1000;
  down = true;
  const r = await call(app, '/api/volcanoes');
  assert.equal(r.status, 200);
  assert.equal(r.json.meta.stale, true);
  assert.ok(r.json.meta.cache_age_s >= 960);
});

test('401 -> login sekali lalu ulang; login kedua dalam 1 jam ditolak', async () => {
  const f = fakeFetch({ unauthorizedOnce: true });
  let t = 5_000_000;
  const magma = createMagmaClient({ baseUrl: 'https://magma.test/data', appId: 'a', secretKey: SECRET, token: 'lama', fetchImpl: f, now: () => t });
  const body = await magma.getJson('/api/v2/volcano/list');
  assert.ok(Array.isArray(body));
  assert.equal(f.calls.filter((c) => c.path.includes('login')).length, 1);
  assert.equal(f.calls.at(-1).auth, 'Bearer token-baru');
  t += 10 * 60 * 1000;
  await assert.rejects(() => magma.login(), /kurang dari 1 jam/);
  assert.equal(f.calls.filter((c) => c.path.includes('login')).length, 1);
});

test('login 429 -> hormati Retry-After, tidak login lagi', async () => {
  let n = 0;
  const f = async () => {
    n += 1;
    return jsonRes(429, { message: 'Login limit reached; reuse your existing token' }, { 'retry-after': '1800' });
  };
  let t = 0;
  const magma = createMagmaClient({ baseUrl: 'https://m.test', appId: 'a', secretKey: SECRET, fetchImpl: f, now: () => t });
  await assert.rejects(() => magma.getJson('/api/v2/volcano/list'), (e) => e.retryAfterS === 1800);
  t = 1799 * 1000; // masih dalam masa Retry-After
  await assert.rejects(() => magma.getJson('/api/v2/volcano/list'), /dibatasi/);
  assert.equal(n, 1);
});

test('status kandang 5 km dari Merapi: gunung, jarak, zona, radius sektor, keputusan', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const r = await call(app, '/api/status?lat=-7.587&lng=110.442');
  assert.equal(r.status, 200);
  const d = r.json.data;
  assert.equal(d.volcano.code, 'MER');
  assert.ok(Math.abs(d.distance_km - 5) < 0.1, `jarak ${d.distance_km}`);
  assert.equal(d.level, 3);
  assert.equal(d.report.radius_km, 3);
  assert.equal(d.report.sector_max_km, 7);
  assert.equal(d.radius_km, 7);
  assert.equal(d.in_radius, true);
  assert.equal(d.in_volcano_zone, true);
  assert.equal(d.decision, 'PINDAHKAN');
  assert.equal(d.is_simulated, false);
  assert.equal(r.json.meta.issued_at, d.report.report_date);
});

test('mode simulasi: level ditimpa, ditandai jelas, tidak di-cache CDN', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const r = await call(app, '/api/status?lat=-7.587&lng=110.442&simulate_level=4');
  assert.equal(r.json.data.level, 4);
  assert.equal(r.json.data.official_level, 3);
  assert.equal(r.json.data.is_simulated, true);
  assert.equal(r.json.meta.is_simulated, true);
  assert.equal(r.json.data.decision, 'TINGGALKAN');
  assert.equal(r.headers['cache-control'], 'no-store');
});

test('jauh dari gunung mana pun -> AMAN dengan catatan', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const r = await call(app, '/api/status?lat=-6.2&lng=106.8'); // Jakarta
  assert.equal(r.json.data.volcano, null);
  assert.equal(r.json.data.decision, 'AMAN');
});

test('report & vona dipetakan dari respons asli', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const rep = await call(app, '/api/volcanoes/mer/report');
  assert.equal(rep.status, 200);
  assert.equal(rep.json.data.code, 'MER');
  assert.ok(rep.json.data.recommendation.length > 50);
  const d = rep.json.data;
  assert.match(d.activity, /guguran lava ke arah Barat Daya/);
  assert.equal(d.wind, 'angin lemah ke arah barat');
  assert.ok(d.weather.includes('°C') && !d.weather.includes('&deg;'));
  assert.ok(d.quakes.length >= 2 && d.quakes[0].startsWith('18 kali gempa Guguran'));
  assert.equal(d.report_period, '12:00-18:00');
  assert.match(d.danger_sector, /sektor selatan-barat daya/);
  assert.ok(rep.json.meta.issued_at);
  const vona = await call(app, '/api/volcanoes/SMR/vona');
  assert.equal(vona.status, 200);
  assert.ok(vona.json.data.length > 0);
  assert.ok(vona.json.data[0].color_code);
  // Teks resmi: "... 1920 FT (600 M) above summit" -> 600 di atas puncak, 3676 + 600 di atas laut.
  assert.equal(vona.json.data[0].ash_height_above_summit_m, 600);
  assert.equal(vona.json.data[0].ash_height_asl_m, 4276);
});

test('laporan "Nihil" tidak ditampilkan sebagai kejadian', async () => {
  const { officialText, windText, sectorText } = await import('../lib/service.js');
  assert.equal(officialText('Nihil'), null);
  assert.equal(officialText('  '), null);
  assert.equal(windText('Cuaca cerah. Suhu 20&deg;C.'), null);
  assert.equal(sectorText('Masyarakat agar tetap tenang.'), null);
});

test('validasi input -> 400, rute asing -> 404, metode lain -> 405', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  assert.equal((await call(app, '/api/zone?lat=20&lng=110')).status, 400);
  assert.equal((await call(app, '/api/zone?lat=abc&lng=110')).status, 400);
  assert.equal((await call(app, '/api/zone')).status, 400);
  assert.equal((await call(app, '/api/volcanoes/MERAPI/report')).status, 404);
  assert.equal((await call(app, '/api/v2/volcano/list')).status, 404);
  assert.equal((await call(app, '/api/status?lat=-7.5&lng=110.4&simulate_level=9')).status, 400);
});

test('rate limit per IP', async () => {
  const app = createApp({ env: env({ RATE_LIMIT_PER_MIN: '2' }), fetchImpl: fakeFetch() });
  await call(app, '/api/health');
  await call(app, '/api/health');
  const r = await call(app, '/api/health');
  assert.equal(r.status, 429);
});

test('token dan secret tidak pernah muncul di respons', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  for (const p of ['/api/health', '/api/volcanoes', '/api/status?lat=-7.587&lng=110.442', '/api/zone?lat=1&lng=1']) {
    const r = await call(app, p);
    assert.ok(!r.raw.includes(SECRET), p);
    assert.ok(!r.raw.includes(TOKEN), p);
  }
});

test('MAGMA mati tanpa cache -> 502/503 dengan pesan, bukan crash', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch({ failAll: true }) });
  const r = await call(app, '/api/volcanoes');
  assert.ok(r.status >= 500 && r.status < 600);
  assert.ok(r.json.error);
});

test('kode gunung yang tidak ada ditolak 404 tanpa menyentuh MAGMA', async () => {
  const f = fakeFetch();
  const app = createApp({ env: env(), fetchImpl: f });
  await call(app, '/api/volcanoes'); // isi cache daftar gunung
  const before = f.calls.length;
  assert.equal((await call(app, '/api/volcanoes/ZZZ/report')).status, 404);
  assert.equal((await call(app, '/api/volcanoes/ZZZ/vona')).status, 404);
  assert.equal(f.calls.length, before, 'tidak boleh ada panggilan ke MAGMA');
});

test('kamera: urut sensor, satu URL https, gunung tanpa kamera -> daftar kosong', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const r = await call(app, '/api/volcanoes/SMR/visual');
  assert.equal(r.status, 200);
  assert.equal(r.json.data.length, 7);
  for (const c of r.json.data) {
    assert.equal(c.volcano_code, 'SMR');
    assert.ok(c.url.startsWith('https://'));
    assert.ok(c.captured_at);
  }
  assert.deepEqual((await call(app, '/api/volcanoes/MER/visual')).json.data, []);
});

test('detail kamera tanpa cache, id divalidasi', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const r = await call(app, '/api/visual/SMR%3AGLD1%3ACCTV%3A0');
  assert.equal(r.status, 200);
  assert.equal(r.json.data.id, 'SMR:GLD1:CCTV:0');
  assert.match(r.headers['cache-control'] ?? '', /no-store|max-age=0/);
  assert.equal((await call(app, '/api/visual/..%2F..%2Fetc')).status, 400);
});

test('gerakan tanah: daftar berkoordinat, detail jadi teks tanpa tag HTML', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const list = await call(app, '/api/ground-movements');
  assert.equal(list.status, 200);
  assert.equal(list.json.data.length, 15);
  assert.ok(Number.isFinite(list.json.data[0].lat));
  const d = await call(app, '/api/ground-movements/65e862d6-9f63-4bca-9e76-f2088a01c3dc');
  assert.equal(d.status, 200);
  const all = [...d.json.data.description, ...d.json.data.recommendation].join(' ');
  assert.ok(d.json.data.recommendation.length > 0);
  assert.ok(!/<[a-z!\/]/i.test(all), 'tidak boleh ada tag HTML');
  assert.ok(d.json.data.photos.length > 0);
  assert.equal((await call(app, '/api/ground-movements/bukan-uuid')).status, 400);
});

test('zona: tingkat KRB dan kerentanan gerakan tanah dari my-location', async () => {
  const app = createApp({ env: env(), fetchImpl: fakeFetch() });
  const z = (await call(app, '/api/zone?lat=-7.542&lng=110.446')).json.data;
  assert.equal(z.volcano_zone.krb_level, 3);
  assert.equal(z.ground_movement.level, 'Tinggi');
  assert.ok(z.ground_movement.remark.length > 10);
});

test('foto kamera diteruskan: hanya nama file sah, host terkunci, tanpa token', async () => {
  const seen = [];
  const jpg = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 1, 2]);
  const app = createApp({
    env: env(),
    fetchImpl: async (url, opts = {}) => {
      seen.push({ url, auth: opts.headers?.Authorization });
      return new Response(url.endsWith('_000.jpg') ? 'bukan gambar' : jpg);
    },
  });
  let sent;
  const headers = {};
  const res = { statusCode: 200, setHeader: (k, v) => (headers[k.toLowerCase()] = v), end: (b) => (sent = b) };
  await app.handle({ method: 'GET', url: '/api/visual-image/2026-12-12_13-22-31_390.jpg', headers: {}, socket: {} }, res);
  assert.equal(res.statusCode, 200);
  assert.equal(headers['content-type'], 'image/jpeg');
  assert.equal(sent.length, jpg.length);
  assert.equal(seen[0].url, 'https://vsi.esdm.go.id/outpost-hub/visual-images/render/2026-12-12_13-22-31_390.jpg');
  assert.equal(seen[0].auth, undefined);
  assert.equal((await call(app, '/api/visual-image/2026-12-12_13-22-31_000.jpg')).status, 502);
  assert.equal((await call(app, '/api/visual-image/..%2F..%2Fdata.jpg')).status, 404);
  assert.equal((await call(app, '/api/visual-image/a.jpg')).status, 404);
});

test('GET /api/quakes/latest: gempa BMKG + jarak ke kandang, cache 5 menit', async () => {
  const bmkg = {
    Infogempa: {
      gempa: {
        Tanggal: '12 Des 2026', Jam: '10:05:11 WIB', DateTime: '2026-12-12T03:05:11+00:00',
        Coordinates: '-7.60,110.40', Magnitude: '4.8', Kedalaman: '10 km',
        Wilayah: '20 km BaratDaya KAB-SLEMAN', Potensi: 'Tidak berpotensi tsunami', Dirasakan: '', Shakemap: 'x.mmi.jpg',
      },
    },
  };
  let n = 0;
  const f = async (url) => {
    if (String(url).startsWith('https://data.bmkg.go.id/')) { n += 1; return jsonRes(200, bmkg); }
    return jsonRes(404, {});
  };
  const app = createApp({ env: env(), fetchImpl: f });
  const r = await call(app, '/api/quakes/latest?lat=-7.542&lng=110.442');
  assert.equal(r.status, 200);
  assert.equal(r.json.data.magnitude, 4.8);
  assert.equal(r.json.data.depth_km, 10);
  assert.equal(r.json.data.source, 'BMKG');
  assert.equal(r.json.data.felt, null);
  assert.ok(r.json.data.distance_km > 5 && r.json.data.distance_km < 10, String(r.json.data.distance_km));
  assert.match(r.json.meta.source, /BMKG/);
  const r2 = await call(app, '/api/quakes/latest');
  assert.equal(r2.json.data.distance_km, null);
  assert.equal(n, 1);
  assert.equal((await call(app, '/api/quakes/latest?lat=99&lng=110')).status, 400);
});

test('GET /api/quakes/latest: BMKG mati -> 502 tanpa bocor detail', async () => {
  const app = createApp({ env: env(), fetchImpl: async () => { throw new Error('down'); } });
  const r = await call(app, '/api/quakes/latest');
  assert.equal(r.status, 502);
  assert.ok(!r.raw.includes(SECRET));
});

test('BMKG: JSON gagal -> cadangan XML', async () => {
  const xml = '<?xml version="1.0"?><Infogempa><gempa><Tanggal>12 Des 2026</Tanggal><Jam>09:05:55 WIB</Jam><DateTime>2026-12-12T02:05:55+00:00</DateTime><point><coordinates>-8.18,118.47</coordinates></point><Magnitude>3.8</Magnitude><Kedalaman>10 km</Kedalaman><Wilayah>Pusat gempa berada di laut 39 km utara Dompu</Wilayah><Potensi>Gempa ini dirasakan</Potensi><Dirasakan>III Bima</Dirasakan><Shakemap>20261212090555.mmi.jpg</Shakemap></gempa></Infogempa>';
  const f = async (url) => {
    if (String(url).endsWith('.json')) throw new Error('ECONNRESET');
    if (String(url).endsWith('.xml')) return new Response(xml, { status: 200 });
    return jsonRes(404, {});
  };
  const r = await call(createApp({ env: env(), fetchImpl: f }), '/api/quakes/latest');
  assert.equal(r.status, 200);
  assert.equal(r.json.data.magnitude, 3.8);
  assert.equal(r.json.data.lat, -8.18);
  assert.equal(r.json.data.felt, 'III Bima');
  assert.equal(r.json.data.time, '2026-12-12T02:05:55.000Z');
});
