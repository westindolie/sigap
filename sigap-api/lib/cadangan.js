// Sumber cadangan (PRD "SIGAP · API Cadangan").
// Prinsip: data cadangan tidak pernah mengubah level gunung atau keputusan kandang,
// hanya mengisi data yang hilang atau kartu pelengkap, dan selalu membawa nama sumber + waktu.

import { haversineKm } from './geo.js';
import { mapAutogempa } from './bmkg.js';

// ---------- util XML sederhana (tanpa paket tambahan) ----------

const decode = (s) =>
  String(s ?? '')
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, '$1')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/&amp;/g, '&')
    .trim();

export const tag = (xml, t) => {
  const m = String(xml).match(new RegExp(`<${t}(?:\\s[^>]*)?>([\\s\\S]*?)</${t}>`));
  return m ? decode(m[1]) : null;
};
const tags = (xml, t) => [...String(xml).matchAll(new RegExp(`<${t}(?:\\s[^>]*)?>([\\s\\S]*?)</${t}>`, 'g'))].map((m) => decode(m[1]));
const blocks = (xml, t) => String(xml).split(`<${t}>`).slice(1).map((b) => b.split(`</${t}>`)[0]);
const capParam = (xml, name) => {
  const m = String(xml).match(new RegExp(`<valueName>${name}</valueName>\\s*<value>([^<]*)</value>`));
  return m ? decode(m[1]) : null;
};
const iso = (s) => {
  const d = s ? new Date(s) : null;
  return d && !Number.isNaN(d.getTime()) ? d.toISOString() : null;
};
const num = (s) => {
  const v = Number(String(s ?? '').replace(',', '.'));
  return s != null && s !== '' && Number.isFinite(v) ? v : null;
};

async function getText(fetchImpl, url, ms = 10000) {
  let res;
  try {
    res = await fetchImpl(url, { headers: { Accept: 'application/xml, text/xml, */*' }, signal: AbortSignal.timeout(ms) });
  } catch {
    throw Object.assign(new Error('Sumber cadangan tidak terjangkau'), { status: 502 });
  }
  if (!res.ok) throw Object.assign(new Error(`Sumber cadangan membalas HTTP ${res.status}`), { status: 502 });
  return res.text();
}

// ---------- 1 + 2. MAGMA CAP publik: cadangan VONA ----------

/** Entri VONA dari feed Atom CAP MAGMA untuk satu kode gunung, terbaru dulu. */
export function parseCapFeed(xml, code, sinceMs) {
  const re = new RegExp(`urn:magma:vona:(\\d{4}${code}\\d+)`, 'i');
  return blocks(xml, 'entry')
    .map((e) => {
      const id = tag(e, 'id')?.match(re)?.[1];
      if (!id) return null;
      const href = String(e).match(/href="([^"]+)"/)?.[1] ?? null;
      return { notice: id, updated: tag(e, 'updated'), title: tag(e, 'title'), summary: tag(e, 'summary'), href };
    })
    .filter((e) => e && (sinceMs == null || Date.parse(e.updated) >= sinceMs))
    .sort((a, b) => Date.parse(b.updated) - Date.parse(a.updated));
}

/** Detail CAP VONA -> bentuk yang sama dengan mapVona (service.js). */
export function mapCapVona(xml, fallback = {}) {
  const color = capParam(xml, 'aviation_color_code') ?? fallback.title?.split('—').pop()?.trim() ?? null;
  const sent = tag(xml, 'sent') ?? fallback.updated ?? null;
  return {
    noticenumber: capParam(xml, 'notice_number') ?? tag(xml, 'identifier') ?? fallback.notice ?? null,
    issued_local: sent,
    issued_utc: iso(sent),
    color_code: color,
    previous_color_code: capParam(xml, 'previous_color_code'),
    ash_height_above_summit_m: num(capParam(xml, 'ash_height_m')),
    ash_height_asl_m: null,
    ash_direction: capParam(xml, 'ash_direction'),
    summary: tag(xml, 'description') ?? fallback.summary ?? null,
    url: tag(xml, 'web'),
    source: 'MAGMA CAP publik',
  };
}

/** VONA beberapa hari terakhir dari endpoint publik MAGMA (tanpa token). */
export async function fetchCapVona(magma, code, sinceMs) {
  const feed = await magma.getText('/api/public/cap/feed');
  const entries = parseCapFeed(feed, code, sinceMs);
  if (!entries.length) return [];
  // Detail hanya untuk yang terbaru (tinggi dan arah abu); sisanya dari ringkasan feed.
  let first;
  try {
    first = mapCapVona(await magma.getText(`/api/public/cap/vona/${encodeURIComponent(entries[0].notice)}`), entries[0]);
  } catch {
    first = mapCapVona('', entries[0]);
  }
  return [first, ...entries.slice(1).map((e) => mapCapVona('', e))];
}

// ---------- 5 + 6. BMKG gempa terkini (M5+) dan gempa dirasakan ----------

export const BMKG_TERKINI = 'https://data.bmkg.go.id/DataMKG/TEWS/gempaterkini.json';
export const BMKG_DIRASAKAN = 'https://data.bmkg.go.id/DataMKG/TEWS/gempadirasakan.json';

export function mapGempaList(body, kind) {
  const list = body?.Infogempa?.gempa;
  return (Array.isArray(list) ? list : [])
    .map((g) => mapAutogempa({ Infogempa: { gempa: g } }))
    .filter((q) => q && q.lat != null && q.lng != null)
    .map((q) => ({ ...q, kind }));
}

export async function fetchRecentQuakes(fetchImpl) {
  const one = async (url, kind) => {
    try {
      const res = await fetchImpl(url, { headers: { Accept: 'application/json' }, signal: AbortSignal.timeout(10000) });
      return res.ok ? mapGempaList(await res.json(), kind) : null;
    } catch {
      return null;
    }
  };
  const [a, b] = await Promise.all([one(BMKG_TERKINI, 'm5'), one(BMKG_DIRASAKAN, 'dirasakan')]);
  if (!a && !b) throw Object.assign(new Error('Server BMKG tidak terjangkau'), { status: 502 });
  // Gempa yang sama bisa ada di dua daftar: gabungkan berdasarkan waktu.
  const byTime = new Map();
  for (const q of [...(b ?? []), ...(a ?? [])]) {
    const k = q.time ?? `${q.lat},${q.lng},${q.date_text}`;
    byTime.set(k, { ...byTime.get(k), ...q, felt: byTime.get(k)?.felt ?? q.felt });
  }
  return [...byTime.values()].sort((x, y) => Date.parse(y.time ?? 0) - Date.parse(x.time ?? 0));
}

/** Gempa dalam jarak maxKm dari titik, terdekat waktu terbaru dulu. */
export function quakesNear(list, lat, lng, maxKm) {
  return list
    .map((q) => ({ ...q, distance_km: Math.round(haversineKm(lat, lng, q.lat, q.lng) * 10) / 10 }))
    .filter((q) => q.distance_km <= maxKm);
}

// ---------- 8. BMKG peringatan dini cuaca (CAP) ----------

export const BMKG_WARNING_RSS = 'https://cuaca.bmkg.go.id/data/public/cap/feed/id/rss.xml';

export function parseWarningRss(xml) {
  return blocks(xml, 'item')
    .map((i) => ({ title: tag(i, 'title'), link: tag(i, 'link'), pub: tag(i, 'pubDate') }))
    .filter((i) => i.link && /^https:\/\/cuaca\.bmkg\.go\.id\//.test(i.link));
}

/** Satu CAP peringatan BMKG -> {event, headline, description, effective, expires, polygons:[[lat,lng]...]} */
export function parseWarningCap(xml) {
  const polygons = tags(xml, 'polygon').map((p) =>
    p
      .split(/\s+/)
      .map((pt) => pt.split(',').map(Number))
      .filter(([a, b]) => Number.isFinite(a) && Number.isFinite(b)),
  );
  return {
    event: tag(xml, 'event'),
    headline: tag(xml, 'headline'),
    description: tag(xml, 'description'),
    effective: iso(tag(xml, 'effective')),
    expires: iso(tag(xml, 'expires')),
    area: tag(xml, 'areaDesc'),
    web: tag(xml, 'web'),
    polygons: polygons.filter((p) => p.length >= 3),
  };
}

/** Titik di dalam poligon [[lat,lng],...] (ray casting). */
export function pointInPolygon(lat, lng, poly) {
  let inside = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [yi, xi] = poly[i];
    const [yj, xj] = poly[j];
    if (yi > lat !== yj > lat && lng < ((xj - xi) * (lat - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

export async function fetchWarnings(fetchImpl) {
  const items = parseWarningRss(await getText(fetchImpl, BMKG_WARNING_RSS));
  const caps = await Promise.all(
    items.map(async (i) => {
      try {
        return { ...parseWarningCap(await getText(fetchImpl, i.link, 8000)), link: i.link };
      } catch {
        return null;
      }
    }),
  );
  return caps.filter(Boolean);
}

/** Peringatan yang masih berlaku dan poligonnya memuat titik kandang. Poligon tidak dikirim ke HP. */
export function warningsAt(list, lat, lng, nowMs) {
  return list
    .filter((w) => !w.expires || Date.parse(w.expires) > nowMs)
    .filter((w) => w.polygons.some((p) => pointInPolygon(lat, lng, p)))
    .map(({ polygons, ...w }) => ({ ...w, source: 'BMKG' }));
}

// ---------- 11. Smithsonian/USGS Weekly Volcanic Activity Report ----------

export const SI_WEEKLY_CAP = 'https://volcano.si.edu/news/WeeklyVolcanoCAP.xml';

export function parseSiWeekly(xml) {
  return blocks(xml, 'info').map((i) => ({
    volcano: capParam(i, 'Volcano Name'),
    new_activity: capParam(i, 'New Activity') === 'Yes',
    headline: tag(i, 'headline'),
    description: tag(i, 'description'),
    web: tag(i, 'web'),
  }));
}

const norm = (s) => String(s ?? '').toLowerCase().replace(/[^a-z]/g, '');

/** Cocokkan nama gunung MAGMA ("Lewotobi Laki-laki") dengan nama GVP ("Lewotobi"). */
export function findWeekly(list, magmaName) {
  const n = norm(magmaName);
  if (!n) return null;
  return list.find((x) => norm(x.volcano) === n) ?? list.find((x) => norm(x.volcano).length >= 4 && n.startsWith(norm(x.volcano))) ?? null;
}
