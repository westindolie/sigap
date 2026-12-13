// Bungkus semua respons dengan atribusi wajib panitia (Ketentuan Teknis 8).

export const SOURCE = 'MAGMA Indonesia, PVMBG';
export const DISCLAIMER =
  'SIGAP bukan kanal peringatan resmi PVMBG. Selalu ikuti arahan resmi PVMBG, BPBD, dan pemerintah setempat.';

/**
 * Bentuk meta untuk satu atau beberapa hasil cache.
 * @param {Array<{fetchedAt:number, stale:boolean}>} results
 */
export function buildMeta(results, now = Date.now(), extra = {}) {
  const list = results.filter(Boolean);
  const oldest = list.length ? Math.min(...list.map((r) => r.fetchedAt)) : now;
  return {
    source: SOURCE,
    disclaimer: DISCLAIMER,
    fetched_at: new Date(oldest).toISOString(),
    cache_age_s: Math.max(0, Math.round((now - oldest) / 1000)),
    stale: list.some((r) => r.stale),
    ...extra,
  };
}

export function sendJson(res, status, body, { cacheSeconds = 0 } = {}) {
  const payload = JSON.stringify(body);
  res.statusCode = status;
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader(
    'Cache-Control',
    status === 200 && cacheSeconds > 0
      ? `public, max-age=0, s-maxage=${cacheSeconds}, stale-while-revalidate=${cacheSeconds * 4}`
      : 'no-store',
  );
  res.end(payload);
}

export function sendError(res, err) {
  const status = Number.isInteger(err?.status) ? err.status : 500;
  const body = {
    error: status === 500 ? 'Terjadi kesalahan di server SIGAP' : err.message,
    meta: { source: SOURCE, disclaimer: DISCLAIMER },
  };
  if (err?.retryAfterS) {
    body.retry_after_s = err.retryAfterS;
    res.setHeader('Retry-After', String(err.retryAfterS));
  }
  sendJson(res, status, body);
}
