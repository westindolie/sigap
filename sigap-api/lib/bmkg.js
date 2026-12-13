// Sumber cadangan BMKG (PRD "API Cadangan" no. 4): gempa terbaru.
// Hanya kartu pelengkap: tidak pernah mengubah level gunung atau keputusan kandang.
// BMKG mewajibkan BMKG dicantumkan sebagai sumber data.

import { haversineKm } from './geo.js';

export const BMKG_AUTOGEMPA = 'https://data.bmkg.go.id/DataMKG/TEWS/autogempa.json';
// HTTPS JSON kadang diputus (ECONNRESET) padahal XML di host yang sama jalan: XML jadi cadangan.
export const BMKG_AUTOGEMPA_XML = 'https://data.bmkg.go.id/DataMKG/TEWS/autogempa.xml';
export const QUAKE_TTL_MS = 5 * 60 * 1000;

const num = (s) => {
  const v = Number(String(s ?? '').replace(',', '.').replace(/[^\d.+-]/g, ''));
  return Number.isFinite(v) ? v : null;
};

/** Ubah respons autogempa.json BMKG menjadi bentuk SIGAP. null jika bentuknya tidak dikenal. */
export function mapAutogempa(body) {
  const g = body?.Infogempa?.gempa;
  if (!g || typeof g !== 'object') return null;
  const [lat, lng] = String(g.Coordinates ?? '')
    .split(',')
    .map((x) => num(x));
  const time = g.DateTime ? new Date(g.DateTime) : null;
  return {
    time: time && !Number.isNaN(time.getTime()) ? time.toISOString() : null,
    date_text: [g.Tanggal, g.Jam].filter(Boolean).join(' ') || null,
    magnitude: num(g.Magnitude),
    depth_km: num(g.Kedalaman),
    lat: lat ?? null,
    lng: lng ?? null,
    region: g.Wilayah ?? null,
    potential: g.Potensi ?? null,
    felt: g.Dirasakan || null,
    shakemap_url: g.Shakemap ? `https://data.bmkg.go.id/DataMKG/TEWS/${encodeURIComponent(g.Shakemap)}` : null,
    source: 'BMKG',
  };
}

/** autogempa.xml -> bentuk yang sama dengan JSON BMKG. */
export function parseAutogempaXml(xml) {
  const tag = (t) => {
    const m = String(xml).match(new RegExp(`<${t}>([\\s\\S]*?)</${t}>`));
    return m ? m[1].trim() : undefined;
  };
  if (!tag('gempa')) return null;
  return {
    Infogempa: {
      gempa: {
        Tanggal: tag('Tanggal'),
        Jam: tag('Jam'),
        DateTime: tag('DateTime'),
        Coordinates: tag('coordinates'),
        Magnitude: tag('Magnitude'),
        Kedalaman: tag('Kedalaman'),
        Wilayah: tag('Wilayah'),
        Potensi: tag('Potensi'),
        Dirasakan: tag('Dirasakan'),
        Shakemap: tag('Shakemap'),
      },
    },
  };
}

async function tryGet(fetchImpl, url, accept) {
  try {
    // Tanpa redirect: 'error': BMKG kadang mengalihkan permintaan ke alamat lain di host yang sama.
    const res = await fetchImpl(url, { headers: { Accept: accept }, signal: AbortSignal.timeout(10000) });
    return res.ok ? res : null;
  } catch {
    return null;
  }
}

export async function fetchLatestQuake(fetchImpl) {
  const j = (await tryGet(fetchImpl, BMKG_AUTOGEMPA, 'application/json')) ?? (await tryGet(fetchImpl, BMKG_AUTOGEMPA, 'application/json'));
  let q = null;
  if (j) {
    try {
      q = mapAutogempa(await j.json());
    } catch {
      q = null;
    }
  }
  if (!q) {
    const x = await tryGet(fetchImpl, BMKG_AUTOGEMPA_XML, 'application/xml');
    if (!x && !j) throw Object.assign(new Error('Server BMKG tidak terjangkau'), { status: 502 });
    if (x) q = mapAutogempa(parseAutogempaXml(await x.text()));
  }
  if (!q) throw Object.assign(new Error('Format data BMKG berubah'), { status: 502 });
  return q;
}

/** Tambahkan jarak ke titik kandang (jika diberikan). */
export function withDistance(q, lat, lng) {
  if (lat == null || lng == null || q.lat == null || q.lng == null) return { ...q, distance_km: null };
  return { ...q, distance_km: Math.round(haversineKm(lat, lng, q.lat, q.lng) * 10) / 10 };
}
