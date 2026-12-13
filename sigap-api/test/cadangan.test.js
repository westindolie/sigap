import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { createApp } from '../lib/app.js';
import {
  parseCapFeed,
  mapCapVona,
  mapGempaList,
  quakesNear,
  parseWarningRss,
  parseWarningCap,
  pointInPolygon,
  warningsAt,
  parseSiWeekly,
  findWeekly,
} from '../lib/cadangan.js';

// Cuplikan respons asli 13 Des 2026 (alamat MAGMA diganti magma.test).
const raw = (n) => fs.readFileSync(new URL(`../samples/${n}`, import.meta.url), 'utf8');
const NOW = Date.parse('2026-12-13T18:00:00+07:00');

test('CAP MAGMA: feed disaring per kode gunung, detail jadi bentuk VONA', () => {
  const smr = parseCapFeed(raw('cap-feed.xml'), 'SMR', NOW - 7 * 86400e3);
  assert.ok(smr.length >= 1);
  assert.ok(smr.every((e) => /^\d{4}SMR\d+$/.test(e.notice)));
  assert.ok(Date.parse(smr[0].updated) >= Date.parse(smr.at(-1).updated));
  assert.deepEqual(parseCapFeed(raw('cap-feed.xml'), 'ZZZ', null), []);
  const v = mapCapVona(raw('cap-vona-SMR.xml'), smr[0]);
  assert.match(v.noticenumber, /SMR/);
  assert.match(v.color_code, /^(GREEN|YELLOW|ORANGE|RED)$/);
  assert.ok(v.issued_utc);
  assert.equal(typeof v.ash_height_above_summit_m, 'number');
  assert.ok(v.ash_direction);
  assert.equal(v.source, 'MAGMA CAP publik');
});

test('BMKG: gempa terkini dan dirasakan, filter jarak', () => {
  const a = mapGempaList(JSON.parse(raw('bmkg-gempaterkini.json')), 'm5');
  const b = mapGempaList(JSON.parse(raw('bmkg-gempadirasakan.json')), 'dirasakan');
  assert.equal(a.length, 15);
  assert.equal(b.length, 15);
  assert.ok(b.every((q) => q.felt));
  const all = [...a, ...b];
  const q = all[0];
  const near = quakesNear(all, q.lat, q.lng, 50);
  assert.ok(near.some((x) => x.distance_km === 0));
  assert.ok(near.every((x) => x.distance_km <= 50));
  assert.equal(mapGempaList({}, 'm5').length, 0);
});

test('BMKG peringatan dini: RSS, CAP, titik di dalam poligon', () => {
  const items = parseWarningRss(raw('bmkg-warning-rss.xml'));
  assert.ok(items.length > 5);
  assert.ok(items.every((i) => i.link.startsWith('https://cuaca.bmkg.go.id/')));
  const w = parseWarningCap(raw('bmkg-warning-cap.xml'));
  assert.ok(w.polygons.length > 0);
  assert.ok(w.headline && w.expires);
  const sq = [[0, 0], [0, 1], [1, 1], [1, 0], [0, 0]];
  assert.equal(pointInPolygon(0.5, 0.5, sq), true);
  assert.equal(pointInPolygon(1.5, 0.5, sq), false);
  // Titik rata-rata sebuah poligon kecil ada di dalamnya; laut lepas tidak kena.
  const p = w.polygons[0];
  const lat = p.reduce((s, x) => s + x[0], 0) / p.length;
  const lng = p.reduce((s, x) => s + x[1], 0) / p.length;
  const before = Date.parse(w.expires) - 60e3;
  const hit = warningsAt([w], lat, lng, before);
  assert.equal(hit.length, 1);
  assert.equal(hit[0].polygons, undefined, 'poligon tidak dikirim ke HP');
  assert.equal(warningsAt([w], -10, 90, before).length, 0);
  assert.equal(warningsAt([w], lat, lng, Date.parse(w.expires) + 60e3).length, 0, 'yang kedaluwarsa dibuang');
});

test('Smithsonian/USGS: laporan mingguan dicocokkan dengan nama MAGMA', () => {
  const list = parseSiWeekly(raw('si-weekly-cap.xml'));
  assert.ok(list.length > 5);
  const sem = findWeekly(list, 'Semeru');
  assert.equal(sem.volcano, 'Semeru');
  assert.match(sem.headline, /Semeru/);
  assert.ok(sem.description.length > 50);
  assert.equal(findWeekly(list, 'Gunung Tidak Ada'), null);
  assert.equal(findWeekly([{ volcano: 'Lewotobi' }], 'Lewotobi Laki-laki').volcano, 'Lewotobi');
  assert.equal(findWeekly(list, ''), null);
});

// ---------- lewat createApp ----------

function xmlRes(body) {
  return new Response(body, { status: 200, headers: { 'content-type': 'application/xml' } });
}

function fetchWith(routes) {
  const calls = [];
  const fn = async (url) => {
    calls.push(String(url));
    for (const [re, res] of routes) if (re.test(String(url))) return typeof res === 'function' ? res(url) : res.clone();
    return new Response('{"message":"not found"}', { status: 404 });
  };
  fn.calls = calls;
  return fn;
}

async function call(app, path) {
  let body = '';
  const res = { statusCode: 200, setHeader() {}, end: (b = '') => (body = b) };
  await app.handle({ method: 'GET', url: path, headers: {}, socket: { remoteAddress: '1.2.3.4' } }, res);
  return { status: res.statusCode, json: body ? JSON.parse(body) : null };
}

const env = { MAGMA_BASE_URL: 'https://magma.test/data', MAGMA_APP_ID: 'a', MAGMA_SECRET_KEY: 'b', MAGMA_TOKEN: 't', RATE_LIMIT_PER_MIN: '1000' };
const volcanoList = JSON.parse(raw('volcano-list.json'));

test('VONA: API v2 gagal 500 -> feed CAP publik MAGMA, diberi label', async () => {
  const f = fetchWith([
    [/\/api\/v2\/volcano\/list$/, new Response(JSON.stringify(volcanoList), { status: 200 })],
    [/\/api\/v2\/volcano\/vona\/filter/, new Response('err', { status: 500 })],
    [/\/api\/public\/cap\/feed$/, xmlRes(raw('cap-feed.xml'))],
    [/\/api\/public\/cap\/vona\//, xmlRes(raw('cap-vona-SMR.xml'))],
  ]);
  const app = createApp({ env, fetchImpl: f, now: () => NOW });
  const r = await call(app, '/api/volcanoes/SMR/vona');
  assert.equal(r.status, 200);
  assert.ok(r.json.data.length >= 1);
  assert.equal(r.json.data[0].source, 'MAGMA CAP publik');
  assert.ok(r.json.data[0].ash_direction);
  assert.match(r.json.meta.fallback, /CAP publik/);
  assert.ok(f.calls.some((u) => u.includes('/api/public/cap/feed')));
});

test('VONA: v2 dan CAP sama-sama gagal -> error, bukan data karangan', async () => {
  const f = fetchWith([
    [/\/api\/v2\/volcano\/list$/, new Response(JSON.stringify(volcanoList), { status: 200 })],
    [/\/api\/v2\/volcano\/vona\/filter/, new Response('err', { status: 500 })],
    [/\/api\/public\/cap\//, new Response('err', { status: 503 })],
  ]);
  const r = await call(createApp({ env, fetchImpl: f, now: () => NOW }), '/api/volcanoes/SMR/vona');
  assert.ok(r.status >= 500);
});

test('rute cadangan: gempa sekitar, peringatan cuaca, laporan mingguan', async () => {
  const w = parseWarningCap(raw('bmkg-warning-cap.xml'));
  const p = w.polygons[0];
  const lat = p.reduce((s, x) => s + x[0], 0) / p.length;
  const lng = p.reduce((s, x) => s + x[1], 0) / p.length;
  const f = fetchWith([
    [/\/api\/v2\/volcano\/list$/, new Response(JSON.stringify(volcanoList), { status: 200 })],
    [/gempaterkini\.json$/, new Response(raw('bmkg-gempaterkini.json'), { status: 200 })],
    [/gempadirasakan\.json$/, new Response(raw('bmkg-gempadirasakan.json'), { status: 200 })],
    [/cap\/feed\/id\/rss\.xml$/, xmlRes(raw('bmkg-warning-rss.xml'))],
    [/_alert\.xml$/, xmlRes(raw('bmkg-warning-cap.xml'))],
    [/WeeklyVolcanoCAP\.xml$/, xmlRes(raw('si-weekly-cap.xml'))],
  ]);
  const app = createApp({ env, fetchImpl: f, now: () => Date.parse(w.expires) - 60e3 });

  const g = await call(app, '/api/quakes/recent?lat=-8.18&lng=118.47&max_km=100');
  assert.equal(g.status, 200);
  assert.match(g.json.meta.source, /BMKG/);
  assert.ok(g.json.data.every((q) => q.distance_km <= 100));
  assert.equal((await call(app, '/api/quakes/recent')).status, 400);

  const pw = await call(app, `/api/warnings?lat=${lat.toFixed(4)}&lng=${lng.toFixed(4)}`);
  assert.equal(pw.status, 200);
  assert.ok(pw.json.data.length >= 1);
  assert.equal(pw.json.data[0].source, 'BMKG');
  assert.equal((await call(app, '/api/warnings?lat=-10&lng=95')).json.data.length, 0);

  const wk = await call(app, '/api/volcanoes/SMR/weekly');
  assert.equal(wk.status, 200);
  assert.equal(wk.json.data.volcano, 'Semeru');
  assert.match(wk.json.meta.disclaimer, /PVMBG/);
});
