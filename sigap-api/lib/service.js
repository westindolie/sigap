// Lapisan data SIGAP: panggil MAGMA lewat cache, ubah ke bentuk yang dipakai APK.

import { haversineKm, parseRadiusKm, parseSectorMaxKm } from './geo.js';
import { roundCoord } from './validate.js';
import { fetchCapVona } from './cadangan.js';
import { decide, severity, LEVEL_LABELS } from './risk.js';

const MIN = 60 * 1000;
export const TTL = {
  volcanoes: 15 * MIN, // level bisa berubah kapan saja; 96 request/hari
  report: 60 * MIN,
  vona: 60 * MIN,
  zone: 30 * 24 * 60 * MIN, // zona KRB per titik jarang berubah
  visual: 5 * MIN, // foto kamera PVMBG diperbarui tiap beberapa menit
  groundList: 60 * MIN,
  groundDetail: 24 * 60 * MIN,
};

const SENSOR_ORDER = { CCTV: 0, IRCAM: 1, THERMAL: 2 };

/** Ubah HTML laporan PVMBG menjadi paragraf teks biasa (buang tag, entitas umum). */
export function htmlToParagraphs(html) {
  const parts = Array.isArray(html) ? html : [html];
  const out = [];
  for (const h of parts) {
    if (typeof h !== 'string') continue;
    const text = h
      .replace(/<!--[\s\S]*?-->/g, '')
      .replace(/<\s*(br|\/p|\/li|\/div|\/h\d|\/tr)\s*\/?>/gi, '\n')
      .replace(/<li[^>]*>/gi, '\n- ')
      .replace(/<[^>]+>/g, '')
      .replace(/&nbsp;/g, ' ')
      .replace(/&amp;/g, '&')
      .replace(/&lt;/g, '<')
      .replace(/&gt;/g, '>')
      .replace(/&quot;/g, '"')
      .replace(/&#39;|&rsquo;|&lsquo;/g, "'")
      .replace(/&ldquo;|&rdquo;/g, '"')
      .replace(/&ndash;|&mdash;/g, '-')
      .replace(/&#(\d+);/g, (_m, n) => String.fromCharCode(Number(n)))
      .replace(/&[a-z]+;/gi, ' ');
    for (const line of text.split('\n')) {
      const t = line.replace(/[ \t\u00a0]+/g, ' ').trim();
      if (t) out.push(t);
    }
  }
  return out;
}

export function mapCamera(c) {
  const urls = Array.isArray(c?.urls) ? c.urls.filter((u) => typeof u === 'string' && u.startsWith('https://')) : [];
  return {
    id: c?.id ?? null,
    volcano_code: c?.volcano_code ?? null,
    volcano_name: c?.volcano_name ?? null,
    station: c?.station ?? null,
    sensor: c?.sensor ?? null,
    captured_at: c?.captured_at ?? null,
    url: urls[0] ?? null,
  };
}

export function mapGroundListItem(g) {
  return {
    id: g.id,
    title: (g.judul ?? '').replace(/\s+/g, ' ').trim(),
    datetime: g.iso_datetime ?? null,
    lat: Number(g.latitude),
    lng: Number(g.longitude),
    province: g.provinsi ?? null,
    regency: g.kabupaten_kota ?? null,
    district: g.kecamatan ?? null,
    village: g.kelurahan ?? null,
    vulnerability: g.kerentanan ?? null,
    thumbnail: typeof g.thumbnail === 'string' ? g.thumbnail : null,
    url: g.share?.url ?? g.url ?? null,
  };
}

export function mapGroundDetail(body) {
  const d = body?.data ?? {};
  const l = d.laporan ?? {};
  const rec = htmlToParagraphs(d.rekomendasi);
  const photos = Array.isArray(l.foto_kejadian) ? l.foto_kejadian.filter((u) => typeof u === 'string') : [];
  return {
    id: l.id ?? null,
    title: (l.judul ?? '').replace(/\s+/g, ' ').trim(),
    datetime: l.iso_datetime ?? null,
    reporter: l.pelapor ?? null,
    description: htmlToParagraphs(l.deskripsi),
    photos,
    recommendation: rec,
    url: d.share?.url ?? null,
  };
}
export const NEAREST_MAX_KM_DEFAULT = 30;

function isoDateUTC(ms) {
  return new Date(ms).toISOString().slice(0, 10);
}

function cleanText(s) {
  return typeof s === 'string' ? s.replace(/\r\n?/g, '\n').trim() : null;
}

const decode = (s) => s.replace(/&deg;/g, '°').replace(/&nbsp;/g, ' ').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();
const nihil = (s) => (s && !/^nihil\.?$/i.test(s) ? s : null);

/** Kalimat resmi apa adanya, tanpa tafsiran. Kosong / "Nihil" -> null. */
export function officialText(s) {
  return typeof s === 'string' ? nihil(decode(s)) : null;
}

/** Potongan kalimat angin dari laporan cuaca resmi, mis. "angin lemah ke arah barat". */
export function windText(weather) {
  const m = typeof weather === 'string' ? decode(weather).match(/angin[^.,;]*/i) : null;
  return m ? m[0].trim() : null;
}

/** Kalimat rekomendasi yang menyebut sektor / alur sungai berbahaya, dikutip utuh. */
export function sectorText(rec) {
  if (typeof rec !== 'string') return null;
  const m = decode(rec).match(/[^.]*\bsektor\b[^.]*\./i);
  return m ? m[0].replace(/^\s*\d+\s*/, '').trim() : null;
}

export function mapVolcano(v) {
  const level = Number(v.ga_status);
  return {
    code: v.ga_code,
    name: v.ga_nama_gapi,
    regency: v.ga_kab_gapi ?? null,
    province: v.ga_prov_gapi ?? null,
    lat: Number(v.ga_lat_gapi),
    lng: Number(v.ga_lon_gapi),
    elevation_m: v.ga_elev_gapi ?? null,
    level,
    level_label: LEVEL_LABELS[level] ?? null,
    level_since: v.since?.date ?? null,
    level_since_timezone: v.since?.timezone ?? null,
    has_vona: Boolean(v.has_vona),
    smithsonian_id: v.smithsonian_id ?? null,
  };
}

export function mapReport(body) {
  const item = Array.isArray(body?.data) ? body.data[0] : null;
  if (!item) return null;
  const lap = item.laporan_terakhir ?? {};
  const rekomendasi = cleanText(lap.rekomendasi);
  const radius = parseRadiusKm(rekomendasi);
  const sector = parseSectorMaxKm(rekomendasi);
  const danger = [radius, sector].filter((x) => x !== null);
  return {
    code: item.gunung_api?.code ?? null,
    name: item.gunung_api?.nama ?? null,
    noticenumber: lap.noticenumber ?? null,
    report_date: lap.tanggal ?? null,
    author: lap.dibuat_oleh ?? null,
    visual: cleanText(lap.visual?.deskripsi),
    // Isi laporan resmi apa adanya: SIGAP tidak menafsirkan arah atau meramal.
    activity: officialText(lap.visual?.lainnya),
    weather: officialText(lap.klimatologi?.deskripsi),
    wind: windText(lap.klimatologi?.deskripsi),
    quakes: (Array.isArray(lap.gempa?.deskripsi) ? lap.gempa.deskripsi : []).map(officialText).filter(Boolean),
    report_period: (item.share?.description ?? '').match(/pukul (\d{2}:\d{2}-\d{2}:\d{2}) WIB/)?.[1] ?? null,
    photo_url: lap.visual?.foto || null,
    recommendation: rekomendasi,
    radius_km: radius, // "radius X km" dari puncak
    sector_max_km: sector, // "sejauh maksimal X km" pada sektor/alur sungai tertentu
    danger_sector: sectorText(rekomendasi),
    // Dipakai untuk "dalam radius": angka terbesar (konservatif). Tetap teks resmi yang berlaku.
    danger_distance_km: danger.length ? Math.max(...danger) : null,
    danger_distance_source: danger.length ? 'parsed_from_recommendation' : null,
    url: item.share?.url ?? item.url ?? null,
  };
}

const num = (x) => (x === null || x === undefined || x === '' || Number.isNaN(Number(x)) ? null : Number(x));
const elev = (v) => {
  const vi = v.volcano_information;
  if (vi && typeof vi === 'object') return vi.elevation;
  return typeof vi === 'string' ? vi.match(/'elevation':\s*([\d.]+)/)?.[1] : null;
};

export function mapVona(v) {
  return {
    noticenumber: v.noticenumber ?? null,
    issued_local: v.issued ?? null,
    issued_utc: v.issued_utc ?? null,
    color_code: v.cu_code ?? null,
    previous_color_code: v.prev_code ?? null,
    // Di VONA MAGMA, vch_asl berisi tinggi DI ATAS PUNCAK (cocok dengan teks resmi
    // "... (600 M) above summit"), jadi dipetakan ke field yang benar.
    ash_height_above_summit_m: num(v.vch_asl),
    ash_height_asl_m: num(v.vch_asl) && num(elev(v)) ? num(v.vch_asl) + num(elev(v)) : null,
    ash_direction: v.vch_other ?? null,
    summary: v.description ?? v.vas ?? null,
    url: v.share?.url ?? null,
  };
}

export function mapZone(body, lat, lng) {
  const d = body?.data ?? {};
  return {
    lat,
    lng,
    province: d.provinsi ?? null,
    regency: d.kab_kota ?? null,
    in_volcano_zone: Boolean(d.volcano),
    volcano_zone: d.volcano
      ? { volcano: d.volcano.namobj ?? null, krb_level: d.volcano.indga ?? null, remark: d.volcano.remark ?? null }
      : null,
    // Bukan KRB, hanya pemodelan sementara. Tampilkan remark apa adanya.
    volcano_advisory: d.volcano_advisory ? { remark: d.volcano_advisory.remark ?? null } : null,
    ground_movement: d.ground_movement
      ? { level: d.ground_movement.unsur ?? null, remark: cleanText(d.ground_movement.keterangan) }
      : null,
    earthquake: d.earthquake ? { class: d.earthquake.kelas ?? null } : null,
    tsunami: d.tsunami ? { level: d.tsunami.unsur ?? null } : null,
  };
}

export function createService({ magma, cache, now = () => Date.now() }) {
  const volcanoes = () =>
    cache.wrap('volcanoes', TTL.volcanoes, async () => {
      const body = await magma.getJson('/api/v2/volcano/list');
      if (!Array.isArray(body)) throw new Error('Format daftar gunung tidak dikenal');
      return body.map(mapVolcano).filter((v) => Number.isFinite(v.lat) && Number.isFinite(v.lng));
    });

  const report = (code) =>
    cache.wrap(`var:${code}`, TTL.report, async () =>
      mapReport(await magma.getJson(`/api/v2/volcano/var/${encodeURIComponent(code)}`)),
    );

  const vona = (code, days = 7) =>
    cache.wrap(`vona:${code}:${days}`, TTL.vona, async () => {
      // end_date sengaja tidak dikirim: MAGMA menolak end_date = hari ini (422
      // "Date must be before today"); tanpa end_date hasil sudah sampai saat ini.
      const since = now() - days * 24 * 60 * MIN;
      const qs = new URLSearchParams({ code, start_date: isoDateUTC(since) });
      try {
        const body = await magma.getJson(`/api/v2/volcano/vona/filter?${qs}`);
        return (Array.isArray(body?.data) ? body.data : []).map(mapVona);
      } catch (err) {
        // PRD API Cadangan no. 1-2: /api/v2 gagal (token, batas, 5xx) -> feed CAP publik MAGMA.
        // Tetap data PVMBG; tiap item membawa source "MAGMA CAP publik".
        if (err?.upstreamStatus === 404) throw err;
        try {
          return await fetchCapVona(magma, code, since);
        } catch {
          throw err;
        }
      }
    });

  const zone = (lat, lng) => {
    const rl = roundCoord(lat);
    const rg = roundCoord(lng);
    return cache.wrap(`zone:${rl},${rg}`, TTL.zone, async () => {
      const qs = new URLSearchParams({ lat: String(rl), lng: String(rg) });
      return mapZone(await magma.getJson(`/api/public/geohazard/my-location?${qs}`, { auth: false }), rl, rg);
    });
  };

  async function nearest(lat, lng, maxKm = NEAREST_MAX_KM_DEFAULT, limit = 3) {
    const vr = await volcanoes();
    const items = vr.value
      .map((v) => ({ ...v, distance_km: Math.round(haversineKm(lat, lng, v.lat, v.lng) * 100) / 100 }))
      .filter((v) => v.distance_km <= maxKm)
      .sort((a, b) => a.distance_km - b.distance_km)
      .slice(0, limit);
    return { items, source: vr };
  }

  async function settle(p) {
    try {
      return await p;
    } catch {
      return null;
    }
  }

  /** Ringkasan satu titik kandang: gunung terdekat + level + radius + zona + saran. */
  async function status(lat, lng, { maxKm = NEAREST_MAX_KM_DEFAULT, simulateLevel = null } = {}) {
    const near = await nearest(lat, lng, maxKm, 1);
    const zr = await settle(zone(lat, lng));
    const v = near.items[0] ?? null;
    const rr = v ? await settle(report(v.code)) : null;

    const official_level = v ? v.level : null;
    const isSimulated = Boolean(v && simulateLevel);
    const level = isSimulated ? simulateLevel : official_level;
    const radius = rr?.value?.danger_distance_km ?? null;
    const inRadius = v && radius !== null ? v.distance_km <= radius : null;
    const inZone = zr ? zr.value.in_volcano_zone : null;
    const decision = v ? decide(level, inRadius, inZone) : 'AMAN';

    return {
      data: {
        point: { lat: roundCoord(lat), lng: roundCoord(lng) },
        volcano: v,
        official_level,
        level,
        level_label: level ? LEVEL_LABELS[level] : null,
        is_simulated: isSimulated,
        distance_km: v?.distance_km ?? null,
        radius_km: radius,
        in_radius: inRadius,
        in_volcano_zone: inZone,
        zone: zr?.value ?? null,
        report: rr?.value ?? null,
        decision,
        decision_severity: severity(decision),
        note: v ? null : `Tidak ada gunung api aktif dalam ${maxKm} km dari titik ini.`,
      },
      results: [near.source, zr, rr],
    };
  }

  /** Foto terbaru kamera PVMBG untuk satu gunung, urut CCTV, IRCAM, termal. */
  const visual = (code) =>
    cache.wrap(`visual:${code}`, TTL.visual, async () => {
      const qs = new URLSearchParams({ volcano_code: code });
      const first = await magma.getJson(`/api/v2/volcano/visual?${qs}`);
      let items = Array.isArray(first?.data?.data) ? first.data.data : [];
      const total = Number(first?.data?.total) || items.length;
      if (total > items.length && items.length > 0) {
        qs.set('page', '2');
        const second = await magma.getJson(`/api/v2/volcano/visual?${qs}`);
        if (Array.isArray(second?.data?.data)) items = items.concat(second.data.data);
      }
      const seen = new Set();
      return items
        .map(mapCamera)
        .filter((c) => c.id && c.url && c.volcano_code === code && !seen.has(c.id) && seen.add(c.id))
        .sort((a, b) => (SENSOR_ORDER[a.sensor] ?? 9) - (SENSOR_ORDER[b.sensor] ?? 9) || a.id.localeCompare(b.id));
    });

  /** Frame terbaru satu kamera, tanpa cache (muat ulang manual). */
  async function visualDetail(id) {
    const body = await magma.getJson(`/api/v2/volcano/visual/${encodeURIComponent(id)}/detail`);
    const c = mapCamera(body?.data);
    if (!c.id || !c.url) throw Object.assign(new Error('Foto kamera tidak tersedia'), { status: 404 });
    return { value: c, fetchedAt: now(), stale: false, fromCache: false };
  }

  /** 15 laporan gerakan tanah terbaru se-Indonesia. App menyaring jarak dan umur sendiri. */
  const groundMovements = () =>
    cache.wrap('ground:list', TTL.groundList, async () => {
      const body = await magma.getJson('/api/v2/ground-movement?page=1');
      return (Array.isArray(body?.data) ? body.data : [])
        .map(mapGroundListItem)
        .filter((g) => g.id && Number.isFinite(g.lat) && Number.isFinite(g.lng));
    });

  const groundMovement = (id) =>
    cache.wrap(`ground:${id}`, TTL.groundDetail, async () =>
      mapGroundDetail(await magma.getJson(`/api/v2/ground-movement/${encodeURIComponent(id)}`)),
    );

  return { volcanoes, report, vona, zone, nearest, status, visual, visualDetail, groundMovements, groundMovement };
}
