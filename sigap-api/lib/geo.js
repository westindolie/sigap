// Perhitungan jarak dan pembacaan radius bahaya dari teks rekomendasi PVMBG.

const R_KM = 6371;
const toRad = (d) => (d * Math.PI) / 180;

/** Jarak dua titik (km) dengan rumus haversine, R = 6371 km. */
export function haversineKm(lat1, lng1, lat2, lng2) {
  const dPhi = toRad(lat2 - lat1);
  const dLambda = toRad(lng2 - lng1);
  const a =
    Math.sin(dPhi / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLambda / 2) ** 2;
  return 2 * R_KM * Math.asin(Math.min(1, Math.sqrt(a)));
}

/**
 * Ambil radius bahaya (km) dari teks rekomendasi resmi.
 * Pola "radius X km|kilometer|m|meter". Jika ada beberapa angka
 * (mis. beda per sektor), ambil yang terbesar. Tidak ketemu -> null.
 */
export function parseRadiusKm(text) {
  if (typeof text !== 'string' || !text) return null;
  const re = /radius\s*(\d+(?:[.,]\d+)?)\s*(km|kilometer|meter|m)\b/gi;
  let max = null;
  for (const m of text.matchAll(re)) {
    const v = Number.parseFloat(m[1].replace(',', '.'));
    if (!Number.isFinite(v)) continue;
    const km = m[2].toLowerCase().startsWith('k') ? v : v / 1000;
    if (max === null || km > max) max = km;
  }
  return max;
}

/**
 * Jarak bahaya per sektor/alur sungai, pola "sejauh (maksimal) X km".
 * Contoh Merapi: "Sungai Bedog ... sejauh maksimal 7 km". Ambil yang terbesar.
 */
export function parseSectorMaxKm(text) {
  if (typeof text !== 'string' || !text) return null;
  const re = /sejauh\s*(?:maksimal|maks\.?|hingga)?\s*(\d+(?:[.,]\d+)?)\s*(km|kilometer|meter|m)\b/gi;
  let max = null;
  for (const m of text.matchAll(re)) {
    const v = Number.parseFloat(m[1].replace(',', '.'));
    if (!Number.isFinite(v)) continue;
    const km = m[2].toLowerCase().startsWith('k') ? v : v / 1000;
    if (max === null || km > max) max = km;
  }
  return max;
}

/** Normalisasi nama gunung untuk pencocokan: huruf kecil, spasi dirapikan. */
export function normalizeName(name) {
  return String(name ?? '')
    .toLowerCase()
    .replace(/\s+/g, ' ')
    .trim();
}
