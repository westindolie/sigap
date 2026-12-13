// Router SIGAP API. Dipakai oleh server lokal (scripts/server.mjs) dan fungsi Vercel (api/index.js).
// Hanya rute di daftar ini yang dilayani; proxy ini bukan relay bebas ke MAGMA.

import { createMagmaClient } from './magma.js';
import { createCache } from './cache.js';
import { createService, NEAREST_MAX_KM_DEFAULT } from './service.js';
import { buildMeta, sendJson, sendError } from './respond.js';
import { fetchLatestQuake, withDistance, QUAKE_TTL_MS } from './bmkg.js';
import { fetchRecentQuakes, quakesNear, fetchWarnings, warningsAt, parseSiWeekly, findWeekly, SI_WEEKLY_CAP } from './cadangan.js';

const MIN_MS = 60 * 1000;
import { askGemini, parseTanya, GEMINI_DEFAULT_MODEL } from './gemini.js';
import { parseLatLng, parseVolcanoCode, parseIntInRange, parseCameraId, parseUuid, BadRequest } from './validate.js';

class NotFound extends Error {
  constructor() {
    super('Rute tidak ditemukan');
    this.status = 404;
  }
}

function createRateLimiter(limitPerMin, now) {
  const hits = new Map(); // ip -> { start, count }
  return (ip) => {
    const t = now();
    const h = hits.get(ip);
    if (!h || t - h.start >= 60000) {
      if (hits.size > 5000) hits.clear();
      hits.set(ip, { start: t, count: 1 });
      return true;
    }
    h.count += 1;
    return h.count <= limitPerMin;
  };
}

async function readJson(req) {
  if (req.body !== undefined && req.body !== null) {
    if (typeof req.body === 'object' && !Buffer.isBuffer(req.body)) return req.body;
    try {
      return JSON.parse(String(req.body));
    } catch {
      throw new BadRequest('Isi permintaan harus JSON');
    }
  }
  const chunks = [];
  let size = 0;
  for await (const c of req) {
    size += c.length;
    if (size > 32 * 1024) throw Object.assign(new Error('Isi permintaan terlalu besar'), { status: 413 });
    chunks.push(c);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString('utf8'));
  } catch {
    throw new BadRequest('Isi permintaan harus JSON');
  }
}

function clientIp(req) {
  const fwd = req.headers['x-forwarded-for'];
  if (typeof fwd === 'string' && fwd) return fwd.split(',')[0].trim();
  return req.socket?.remoteAddress ?? 'unknown';
}

// Foto kamera PVMBG diteruskan lewat server: dari jaringan seluler, server foto MAGMA
// sering tidak terjangkau sama sekali. Host dan folder dikunci, klien hanya memberi nama file.
const IMAGE_BASE = 'https://vsi.esdm.go.id/outpost-hub/visual-images/render/';
const IMAGE_MAX_BYTES = 4 * 1024 * 1024;

async function fetchImage(file, fetchImpl) {
  let res;
  try {
    res = await fetchImpl(IMAGE_BASE + file, { signal: AbortSignal.timeout(25000), redirect: 'error' });
  } catch {
    throw Object.assign(new Error('Server foto MAGMA tidak terjangkau'), { status: 502 });
  }
  if (!res.ok) throw Object.assign(new Error('Foto tidak tersedia'), { status: res.status === 404 ? 404 : 502 });
  const bytes = Buffer.from(await res.arrayBuffer());
  const isJpeg = bytes.length > 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  if (!isJpeg || bytes.length > IMAGE_MAX_BYTES) throw Object.assign(new Error('Foto tidak valid'), { status: 502 });
  return bytes;
}

export function createApp({ env = process.env, fetchImpl, now = () => Date.now() } = {}) {
  const magma = createMagmaClient({
    baseUrl: env.MAGMA_BASE_URL,
    appId: env.MAGMA_APP_ID,
    secretKey: env.MAGMA_SECRET_KEY,
    token: env.MAGMA_TOKEN,
    tokenExpiresAt: env.MAGMA_TOKEN_EXPIRES_AT,
    fetchImpl,
    now,
  });
  const cache = createCache({ now });
  const svc = createService({ magma, cache, now });
  const allow = createRateLimiter(Number(env.RATE_LIMIT_PER_MIN) || 60, now);
  const allowAi = createRateLimiter(Number(env.AI_RATE_LIMIT_PER_MIN) || 10, now);
  const geminiModel = env.GEMINI_MODEL || GEMINI_DEFAULT_MODEL;
  const startedAt = now();

  // Tolak kode yang tidak ada di daftar gunung (cache) sebelum menghubungi MAGMA,
  // supaya 17.576 kombinasi 3 huruf tidak bisa menghabiskan kuota MAGMA.
  // Jika daftar gunung sendiri tidak terjangkau, lolos saja (jangan memblokir data nyata).
  async function requireKnownVolcano(code) {
    let list;
    try {
      list = (await svc.volcanoes()).value;
    } catch {
      return;
    }
    if (!list.some((v) => v.code === code)) {
      throw Object.assign(new Error('Kode gunung tidak dikenal'), { status: 404 });
    }
  }

  const routes = [
    {
      re: /^\/api\/health$/,
      cache: 0,
      run: async () => ({
        body: {
          data: {
            ok: true,
            uptime_s: Math.round((now() - startedAt) / 1000),
            magma: magma.info(),
            ai: { configured: Boolean(env.GEMINI_API_KEY), model: geminiModel },
          },
          meta: buildMeta([], now()),
        },
      }),
    },
    {
      re: /^\/api\/volcanoes$/,
      cache: 120,
      run: async () => {
        const r = await svc.volcanoes();
        return { body: { data: r.value, meta: buildMeta([r], now()) } };
      },
    },
    {
      re: /^\/api\/volcanoes\/([A-Za-z]{3})\/report$/,
      cache: 600,
      run: async (m) => {
        const code = parseVolcanoCode(m[1]);
        await requireKnownVolcano(code);
        const r = await svc.report(code);
        if (!r.value) throw Object.assign(new Error('Belum ada laporan untuk gunung ini'), { status: 404 });
        return { body: { data: r.value, meta: buildMeta([r], now(), { issued_at: r.value.report_date }) } };
      },
    },
    {
      re: /^\/api\/volcanoes\/([A-Za-z]{3})\/vona$/,
      cache: 600,
      run: async (m, q) => {
        const days = parseIntInRange(q.get('days'), 'days', 1, 30, 7);
        const code = parseVolcanoCode(m[1]);
        await requireKnownVolcano(code);
        const r = await svc.vona(code, days);
        const cap = r.value.some((v) => v.source);
        return {
          body: {
            data: r.value,
            meta: buildMeta([r], now(), cap ? { fallback: 'MAGMA CAP publik (/api/public/cap), API v2 sedang gagal' } : {}),
          },
        };
      },
    },
    {
      re: /^\/api\/volcanoes\/([A-Za-z]{3})\/visual$/,
      cache: 120,
      run: async (m) => {
        const code = parseVolcanoCode(m[1]);
        await requireKnownVolcano(code);
        const r = await svc.visual(code);
        return { body: { data: r.value, meta: buildMeta([r], now()) } };
      },
    },
    {
      re: /^\/api\/visual\/([^/]+)$/,
      cache: 0,
      run: async (m) => {
        const id = parseCameraId(m[1]);
        await requireKnownVolcano(id.slice(0, 3));
        const r = await svc.visualDetail(id);
        return { body: { data: r.value, meta: buildMeta([r], now()) }, noCache: true };
      },
    },
    {
      re: /^\/api\/visual-image\/(\d{4}-\d{2}-\d{2}_\d{2}-\d{2}-\d{2}_\d{1,6}\.jpg)$/,
      cache: 86400,
      run: async (m) => ({ image: await fetchImage(m[1], fetchImpl ?? globalThis.fetch) }),
    },
    {
      re: /^\/api\/ground-movements$/,
      cache: 600,
      run: async () => {
        const r = await svc.groundMovements();
        return { body: { data: r.value, meta: buildMeta([r], now()) } };
      },
    },
    {
      re: /^\/api\/ground-movements\/([^/]+)$/,
      cache: 3600,
      run: async (m) => {
        const id = parseUuid(m[1]);
        const r = await svc.groundMovement(id);
        return { body: { data: r.value, meta: buildMeta([r], now()) } };
      },
    },
    {
      // Cadangan BMKG: gempa terbaru, lat/lng opsional untuk jarak ke kandang.
      re: /^\/api\/quakes\/latest$/,
      cache: 300,
      run: async (_m, q) => {
        const pt = q.has('lat') || q.has('lng') ? parseLatLng(q) : { lat: null, lng: null };
        const r = await cache.wrap('bmkg:autogempa', QUAKE_TTL_MS, () => fetchLatestQuake(fetchImpl ?? globalThis.fetch));
        return {
          body: {
            data: withDistance(r.value, pt.lat, pt.lng),
            meta: buildMeta([r], now(), {
              source: 'BMKG (data.bmkg.go.id)',
              disclaimer: 'Data gempa dari BMKG. Tidak mengubah status gunung api dari PVMBG.',
            }),
          },
        };
      },
    },
    {
      // Cadangan BMKG no. 5-6: gempa M5+ dan gempa dirasakan di sekitar kandang.
      re: /^\/api\/quakes\/recent$/,
      cache: 900,
      run: async (_m, q) => {
        const { lat, lng } = parseLatLng(q);
        const maxKm = parseIntInRange(q.get('max_km'), 'max_km', 10, 500, 150);
        const r = await cache.wrap('bmkg:recent', 15 * MIN_MS, () => fetchRecentQuakes(fetchImpl ?? globalThis.fetch));
        return {
          body: {
            data: quakesNear(r.value, lat, lng, maxKm),
            meta: buildMeta([r], now(), {
              source: 'BMKG (data.bmkg.go.id)',
              disclaimer: 'Data gempa dari BMKG. Tidak mengubah status gunung api dari PVMBG.',
            }),
          },
        };
      },
    },
    {
      // Cadangan BMKG no. 8: peringatan dini cuaca yang wilayahnya memuat titik kandang.
      re: /^\/api\/warnings$/,
      cache: 900,
      run: async (_m, q) => {
        const { lat, lng } = parseLatLng(q);
        const r = await cache.wrap('bmkg:warnings', 15 * MIN_MS, () => fetchWarnings(fetchImpl ?? globalThis.fetch));
        return {
          body: {
            data: warningsAt(r.value, lat, lng, now()),
            meta: buildMeta([r], now(), {
              source: 'BMKG (cuaca.bmkg.go.id, peringatan dini CAP)',
              disclaimer: 'Peringatan cuaca dari BMKG. Tidak mengubah status gunung api dari PVMBG.',
            }),
          },
        };
      },
    },
    {
      // Cadangan no. 11: laporan mingguan Smithsonian/USGS (catatan konteks, bahasa Inggris).
      re: /^\/api\/volcanoes\/([A-Za-z]{3})\/weekly$/,
      cache: 21600,
      run: async (m) => {
        const code = parseVolcanoCode(m[1]);
        await requireKnownVolcano(code);
        let name = null;
        try {
          name = (await svc.volcanoes()).value.find((v) => v.code === code)?.name ?? null;
        } catch {
          name = null;
        }
        const r = await cache.wrap('si:weekly', 24 * 60 * MIN_MS, async () => {
          const res = await (fetchImpl ?? globalThis.fetch)(SI_WEEKLY_CAP, {
            headers: { 'User-Agent': 'SIGAP/1.5 (aplikasi peternak, hackathon MAGMA)', Accept: 'application/xml' },
            signal: AbortSignal.timeout(10000),
          });
          if (!res.ok) throw Object.assign(new Error(`Smithsonian tidak terjangkau (HTTP ${res.status})`), { status: 502 });
          return parseSiWeekly(await res.text());
        });
        return {
          body: {
            data: findWeekly(r.value, name),
            meta: buildMeta([r], now(), {
              source: 'Smithsonian/USGS Weekly Volcanic Activity Report',
              disclaimer: 'Laporan sementara dan bisa berubah. Status resmi tetap dari PVMBG.',
            }),
          },
        };
      },
    },
    {
      re: /^\/api\/zone$/,
      cache: 86400,
      run: async (_m, q) => {
        const { lat, lng } = parseLatLng(q);
        const r = await svc.zone(lat, lng);
        return { body: { data: r.value, meta: buildMeta([r], now()) } };
      },
    },
    {
      re: /^\/api\/nearest$/,
      cache: 120,
      run: async (_m, q) => {
        const { lat, lng } = parseLatLng(q);
        const maxKm = parseIntInRange(q.get('max_km'), 'max_km', 1, 200, NEAREST_MAX_KM_DEFAULT);
        const limit = parseIntInRange(q.get('limit'), 'limit', 1, 10, 3);
        const r = await svc.nearest(lat, lng, maxKm, limit);
        return { body: { data: r.items, meta: buildMeta([r.source], now()) } };
      },
    },
    {
      re: /^\/api\/status$/,
      cache: 120,
      run: async (_m, q) => {
        const { lat, lng } = parseLatLng(q);
        const maxKm = parseIntInRange(q.get('max_km'), 'max_km', 1, 200, NEAREST_MAX_KM_DEFAULT);
        const simulateLevel = parseIntInRange(q.get('simulate_level'), 'simulate_level', 1, 4, null);
        const r = await svc.status(lat, lng, { maxKm, simulateLevel });
        const meta = buildMeta(r.results, now(), {
          issued_at: r.data.report?.report_date ?? r.data.volcano?.level_since ?? null,
          is_simulated: r.data.is_simulated,
          ...(r.data.is_simulated ? { simulation_notice: 'MODE SIMULASI: level bukan data resmi.' } : {}),
        });
        return { body: { data: r.data, meta }, noCache: r.data.is_simulated };
      },
    },
  ];

  async function handle(req, res, pathOverride) {
    try {
      if (req.method === 'OPTIONS') {
        res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
        res.setHeader('Access-Control-Allow-Headers', 'Accept, Content-Type');
        res.statusCode = 204;
        return res.end();
      }
      const url = new URL(req.url, 'http://localhost');
      const path = (pathOverride ?? url.pathname).replace(/\/+$/, '') || '/';
      if (req.method === 'POST' && path === '/api/tanya') {
        if (!allowAi(clientIp(req))) {
          throw Object.assign(new Error('Terlalu banyak pertanyaan, coba lagi sebentar'), { status: 429, retryAfterS: 60 });
        }
        const input = parseTanya(await readJson(req));
        const out = await askGemini(input, { apiKey: env.GEMINI_API_KEY, model: geminiModel, fetchImpl: fetchImpl ?? globalThis.fetch });
        return sendJson(
          res,
          200,
          { data: out, meta: { source: 'Gemini (Google), dari Pedoman Ditjen PKH 2023, Permentan 14/2024, USGS', fetched_at: new Date(now()).toISOString() } },
          { cacheSeconds: 0 },
        );
      }
      if (req.method !== 'GET') {
        throw Object.assign(new Error('Hanya metode GET yang didukung'), { status: 405 });
      }
      if (!allow(clientIp(req))) {
        throw Object.assign(new Error('Terlalu banyak permintaan, coba lagi sebentar'), { status: 429, retryAfterS: 60 });
      }
      for (const route of routes) {
        const m = path.match(route.re);
        if (!m) continue;
        const out = await route.run(m, url.searchParams);
        if (out.image) {
          res.statusCode = 200;
          res.setHeader('Content-Type', 'image/jpeg');
          res.setHeader('Content-Length', out.image.length);
          res.setHeader('Cache-Control', 'public, max-age=86400, s-maxage=86400, immutable');
          res.setHeader('X-Content-Type-Options', 'nosniff');
          return res.end(out.image);
        }
        return sendJson(res, 200, out.body, { cacheSeconds: out.noCache ? 0 : route.cache });
      }
      throw new NotFound();
    } catch (err) {
      if (!(err instanceof BadRequest) && !(err instanceof NotFound) && !(err?.status < 500)) {
        // Log hanya pesan, tanpa header/URL yang bisa memuat token atau secret.
        console.error('[sigap-api]', err?.message ?? err);
      }
      return sendError(res, err);
    }
  }

  return { handle, magma, svc };
}
