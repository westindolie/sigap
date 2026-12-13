// Validasi masukan dari klien. Semua yang tidak lolos -> HTTP 400.

export class BadRequest extends Error {
  constructor(message) {
    super(message);
    this.status = 400;
  }
}

// Rentang yang diterima endpoint my-location MAGMA (wilayah Indonesia).
export const LAT_MIN = -11.5;
export const LAT_MAX = 6.5;
export const LNG_MIN = 94.5;
export const LNG_MAX = 141.5;

function num(raw, name) {
  if (raw === undefined || raw === null || raw === '') throw new BadRequest(`Parameter ${name} wajib diisi`);
  if (!/^-?\d{1,3}(\.\d{1,8})?$/.test(String(raw))) throw new BadRequest(`Parameter ${name} harus angka desimal`);
  return Number(raw);
}

/** Validasi lat/lng dalam wilayah Indonesia. */
export function parseLatLng(params) {
  const lat = num(params.get('lat'), 'lat');
  const lng = num(params.get('lng'), 'lng');
  if (lat < LAT_MIN || lat > LAT_MAX) throw new BadRequest(`lat harus di antara ${LAT_MIN} dan ${LAT_MAX}`);
  if (lng < LNG_MIN || lng > LNG_MAX) throw new BadRequest(`lng harus di antara ${LNG_MIN} dan ${LNG_MAX}`);
  return { lat, lng };
}

/** Kode gunung MAGMA: tiga huruf kapital, mis. MER, KRA. */
export function parseVolcanoCode(raw) {
  const code = String(raw ?? '').toUpperCase();
  if (!/^[A-Z]{3}$/.test(code)) throw new BadRequest('Kode gunung harus 3 huruf, mis. MER');
  return code;
}

/** Bilangan bulat opsional dalam rentang. */
export function parseIntInRange(raw, name, min, max, fallback) {
  if (raw === undefined || raw === null || raw === '') return fallback;
  if (!/^\d{1,4}$/.test(String(raw))) throw new BadRequest(`${name} harus bilangan bulat`);
  const v = Number(raw);
  if (v < min || v > max) throw new BadRequest(`${name} harus di antara ${min} dan ${max}`);
  return v;
}

/** Bulatkan koordinat ke 3 desimal (~110 m) untuk kunci cache dan privasi. */
export function roundCoord(v) {
  return Math.round(v * 1000) / 1000;
}

/** Id kamera MAGMA, mis. SMR:GLD1:CCTV:0. */
export function parseCameraId(raw) {
  const id = decodeURIComponent(String(raw ?? '')).toUpperCase();
  if (!/^[A-Z]{3}:[A-Z0-9_-]{1,12}:[A-Z]{2,10}:\d{1,2}$/.test(id)) throw new BadRequest('Id kamera tidak valid');
  return id;
}

/** Id laporan gerakan tanah: UUID. */
export function parseUuid(raw) {
  const id = String(raw ?? '').toLowerCase();
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(id)) throw new BadRequest('Id laporan tidak valid');
  return id;
}
