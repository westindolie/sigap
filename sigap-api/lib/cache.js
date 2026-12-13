// Cache in-memory sederhana dengan TTL, dedupe permintaan yang sedang jalan,
// dan fallback ke data lama (ditandai stale) jika sumber gagal.

export function createCache({ now = () => Date.now(), maxEntries = 2000 } = {}) {
  const store = new Map(); // key -> { value, fetchedAt }
  const inflight = new Map(); // key -> Promise

  function set(key, value) {
    if (store.size >= maxEntries && !store.has(key)) {
      store.delete(store.keys().next().value); // buang entri tertua
    }
    store.set(key, { value, fetchedAt: now() });
  }

  /**
   * Ambil dari cache jika belum kedaluwarsa; jika sudah, panggil loader.
   * Jika loader gagal dan masih ada data lama, kembalikan data lama dengan stale=true.
   * Hasil: { value, fetchedAt, stale, fromCache }
   */
  async function wrap(key, ttlMs, loader) {
    const hit = store.get(key);
    if (hit && now() - hit.fetchedAt < ttlMs) {
      return { value: hit.value, fetchedAt: hit.fetchedAt, stale: false, fromCache: true };
    }
    if (inflight.has(key)) return inflight.get(key);

    const p = (async () => {
      try {
        const value = await loader();
        set(key, value);
        return { value, fetchedAt: store.get(key).fetchedAt, stale: false, fromCache: false };
      } catch (err) {
        if (hit) return { value: hit.value, fetchedAt: hit.fetchedAt, stale: true, fromCache: true, error: err };
        throw err;
      } finally {
        inflight.delete(key);
      }
    })();
    inflight.set(key, p);
    return p;
  }

  return { wrap, set, get: (k) => store.get(k), clear: () => store.clear(), size: () => store.size };
}
