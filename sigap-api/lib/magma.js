// Klien MAGMA API. Hanya dipakai di server.
// - Token Bearer dibaca dari env (MAGMA_TOKEN). Login hanya jika token kosong
//   atau ditolak (401), dan tidak pernah lebih dari 1x per jam per instance.
// - Hormati 429 + Retry-After, jangan ulang dalam loop.
// - Secret, token, dan URL login tidak pernah ditulis ke log atau respons.

export class UpstreamError extends Error {
  constructor(message, { status = 502, upstreamStatus, retryAfterS } = {}) {
    super(message);
    this.status = status;
    this.upstreamStatus = upstreamStatus;
    this.retryAfterS = retryAfterS;
  }
}

const LOGIN_COOLDOWN_MS = 60 * 60 * 1000;

export function createMagmaClient({
  baseUrl,
  appId,
  secretKey,
  token,
  tokenExpiresAt,
  fetchImpl = globalThis.fetch,
  now = () => Date.now(),
  timeoutMs = 20000,
} = {}) {
  if (!baseUrl) throw new Error('MAGMA_BASE_URL belum diisi');
  const base = baseUrl.replace(/\/+$/, '');

  const state = {
    token: token || null,
    tokenExpiresAt: tokenExpiresAt || null,
    lastLoginAt: null,
    loginBlockedUntil: 0,
    apiBlockedUntil: 0,
    loginCount: 0,
    loginPromise: null,
  };

  async function login() {
    if (state.loginPromise) return state.loginPromise;
    if (!appId || !secretKey) throw new UpstreamError('Kredensial MAGMA belum dikonfigurasi', { status: 503 });
    const t = now();
    if (t < state.loginBlockedUntil) {
      throw new UpstreamError('Login MAGMA sedang dibatasi, coba lagi nanti', {
        status: 503,
        retryAfterS: Math.ceil((state.loginBlockedUntil - t) / 1000),
      });
    }
    if (state.lastLoginAt && t - state.lastLoginAt < LOGIN_COOLDOWN_MS) {
      throw new UpstreamError('Login MAGMA sudah dilakukan kurang dari 1 jam lalu', { status: 503 });
    }

    state.loginPromise = (async () => {
      state.lastLoginAt = now();
      state.loginCount += 1;
      const qs = new URLSearchParams({ app_id: appId, secret_key: secretKey });
      let res;
      try {
        res = await fetchImpl(`${base}/api/login/stakeholder?${qs}`, {
          method: 'POST',
          headers: { Accept: 'application/json' },
          signal: AbortSignal.timeout(timeoutMs),
        });
      } catch {
        throw new UpstreamError('Gagal menghubungi server login MAGMA');
      }
      if (res.status === 429) {
        const ra = Number(res.headers.get('retry-after')) || 3600;
        state.loginBlockedUntil = now() + ra * 1000;
        throw new UpstreamError('Batas login MAGMA tercapai', { status: 503, upstreamStatus: 429, retryAfterS: ra });
      }
      if (!res.ok) {
        // 401/403: kredensial salah atau dicabut. Jangan coba lagi sejam.
        state.loginBlockedUntil = now() + LOGIN_COOLDOWN_MS;
        throw new UpstreamError(`Login MAGMA ditolak (HTTP ${res.status})`, { status: 503, upstreamStatus: res.status });
      }
      const body = await res.json();
      if (!body?.token) throw new UpstreamError('Respons login MAGMA tanpa token');
      state.token = body.token;
      state.tokenExpiresAt = body.expired_at ?? null;
      return { expired_at: body.expired_at, days_remaining: body.days_remaining };
    })();

    try {
      return await state.loginPromise;
    } finally {
      state.loginPromise = null;
    }
  }

  async function rawGet(path, { auth }) {
    const headers = { Accept: 'application/json' };
    if (auth) headers.Authorization = `Bearer ${state.token}`;
    try {
      return await fetchImpl(`${base}${path}`, { headers, signal: AbortSignal.timeout(timeoutMs) });
    } catch {
      throw new UpstreamError('MAGMA API tidak dapat dihubungi atau timeout');
    }
  }

  /** GET JSON dari MAGMA. auth=true untuk /api/v2/**. */
  async function getJson(path, { auth = true } = {}) {
    const t = now();
    if (auth && t < state.apiBlockedUntil) {
      throw new UpstreamError('Batas request MAGMA tercapai, memakai cache', {
        status: 503,
        retryAfterS: Math.ceil((state.apiBlockedUntil - t) / 1000),
      });
    }
    if (auth && !state.token) await login();

    let res = await rawGet(path, { auth });
    if (auth && res.status === 401) {
      await login(); // sekali saja
      res = await rawGet(path, { auth });
    }
    if (res.status === 429) {
      const ra = Number(res.headers.get('retry-after')) || 60;
      if (auth) state.apiBlockedUntil = now() + ra * 1000;
      throw new UpstreamError('Batas request MAGMA tercapai', { status: 503, upstreamStatus: 429, retryAfterS: ra });
    }
    if (res.status === 404) throw new UpstreamError('Data tidak ditemukan di MAGMA', { status: 404, upstreamStatus: 404 });
    if (!res.ok) throw new UpstreamError(`MAGMA membalas HTTP ${res.status}`, { upstreamStatus: res.status });
    try {
      return await res.json();
    } catch {
      throw new UpstreamError('Respons MAGMA bukan JSON yang valid');
    }
  }

  /** GET teks (XML) dari endpoint publik MAGMA, tanpa token. Dipakai sumber cadangan CAP. */
  async function getText(path) {
    const res = await rawGet(path, { auth: false });
    if (!res.ok) throw new UpstreamError(`MAGMA membalas HTTP ${res.status}`, { upstreamStatus: res.status });
    return res.text();
  }

  function info() {
    return {
      has_token: Boolean(state.token),
      token_expires_at: state.tokenExpiresAt,
      logins_this_instance: state.loginCount,
      last_login_at: state.lastLoginAt ? new Date(state.lastLoginAt).toISOString() : null,
    };
  }

  return { getJson, getText, login, info };
}
