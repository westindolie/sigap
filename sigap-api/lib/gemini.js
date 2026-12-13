// Tanya SIGAP daring: jawab pertanyaan bebas peternak dengan Gemini, HANYA dari poin
// pengetahuan bersumber yang dikirim aplikasi (Pedoman Ditjen PKH 2023, Permentan 14/2024, USGS).
// Kunci GEMINI_API_KEY hanya di server. Status cek tetap ditentukan aturan di HP, bukan oleh model.

export const GEMINI_DEFAULT_MODEL = 'gemini-2.5-flash';
const ENDPOINT = 'https://generativelanguage.googleapis.com/v1beta/models/';

const MAX_Q = 300;
const MAX_POINTS = 80;
const MAX_POINT_CHARS = 600;
const MAX_TOTAL_CHARS = 20000;
const ID_RE = /^[UPR]-\d{1,3}$/;

export class TanyaError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

/** Validasi isi permintaan dari aplikasi. */
export function parseTanya(body) {
  if (!body || typeof body !== 'object') throw new TanyaError('Isi permintaan harus JSON');
  const q = typeof body.q === 'string' ? body.q.trim() : '';
  if (!q || q.length > MAX_Q) throw new TanyaError(`Pertanyaan wajib diisi, maksimal ${MAX_Q} huruf`);
  if (!Array.isArray(body.points) || body.points.length === 0 || body.points.length > MAX_POINTS) {
    throw new TanyaError('Poin pengetahuan tidak valid');
  }
  let total = 0;
  const points = body.points.map((p) => {
    if (!p || !ID_RE.test(String(p.id)) || typeof p.text !== 'string' || p.text.length > MAX_POINT_CHARS) {
      throw new TanyaError('Poin pengetahuan tidak valid');
    }
    total += p.text.length;
    return { id: String(p.id), text: p.text };
  });
  if (total > MAX_TOTAL_CHARS) throw new TanyaError('Poin pengetahuan terlalu panjang');
  const c = body.context && typeof body.context === 'object' ? body.context : {};
  const str = (v, n) => (typeof v === 'string' ? v.slice(0, n) : '');
  const context = {
    volcano: str(c.volcano, 40),
    level: Number.isInteger(c.level) && c.level >= 1 && c.level <= 4 ? c.level : null,
    decision: str(c.decision, 20),
    stay_away: c.stay_away === true,
  };
  return { q, points, context };
}

const SYSTEM = `Kamu adalah asisten Tanya SIGAP untuk peternak kecil di lereng gunung api Indonesia.
Aturan wajib:
1. Jawab HANYA dari POIN PENGETAHUAN yang diberikan. Jangan memakai pengetahuan lain.
2. Jika jawabannya tidak ada di poin, isi answer dengan "TIDAK_ADA" dan sources kosong.
3. Bahasa Indonesia sederhana untuk peternak, paling banyak 3 kalimat pendek, tanpa markdown.
4. Jangan menentukan penyakit (diagnosis), jangan menyebut nama obat, vitamin, atau dosis, jangan menyarankan memotong atau menyembelih ternak. Untuk hal itu arahkan ke petugas kesehatan hewan.
5. Jangan pernah menyatakan rumput atau pakan yang tertutup abu aman dimakan.
6. Jangan mengubah atau menebak status gunung. Status resmi hanya dari PVMBG.
7. Jika kandang di zona bahaya, jangan menyarankan pergi ke kandang.
8. sources berisi kode poin yang benar-benar dipakai, misalnya ["U-07"].`;

const FORBIDDEN = /\b(dosis|\d+\s?(mg|ml|cc|gram)\b|antibiotik|oksitetrasiklin|ivermectin|penisilin|sembelih|disembelih)/i;

function prompt({ q, points, context }) {
  const ctx = [
    context.volcano && `Gunung terdekat: ${context.volcano}${context.level ? `, Level ${context.level}` : ''}.`,
    context.decision && `Saran SIGAP untuk kandang: ${context.decision}.`,
    context.stay_away && 'Kandang di zona bahaya: peternak tidak boleh kembali ke kandang.',
  ].filter(Boolean).join(' ');
  return `POIN PENGETAHUAN:\n${points.map((p) => `[${p.id}] ${p.text}`).join('\n')}\n\nKONTEKS: ${ctx || '-'}\n\nPERTANYAAN PETERNAK: ${q}`;
}

/**
 * Panggil Gemini. Hasil: { answer, sources, model } atau answer null bila tidak ada di panduan
 * atau jawaban tidak lolos penyaring.
 */
export async function askGemini(input, { apiKey, model = GEMINI_DEFAULT_MODEL, fetchImpl = globalThis.fetch, timeoutMs = 15000 }) {
  if (!apiKey) throw new TanyaError('Tanya AI daring belum dikonfigurasi', 503);
  let res;
  try {
    res = await fetchImpl(`${ENDPOINT}${encodeURIComponent(model)}:generateContent`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': apiKey },
      signal: AbortSignal.timeout(timeoutMs),
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: SYSTEM }] },
        contents: [{ role: 'user', parts: [{ text: prompt(input) }] }],
        generationConfig: {
          temperature: 0.2,
          maxOutputTokens: 400,
          responseMimeType: 'application/json',
          responseSchema: {
            type: 'OBJECT',
            properties: { answer: { type: 'STRING' }, sources: { type: 'ARRAY', items: { type: 'STRING' } } },
            required: ['answer', 'sources'],
          },
          thinkingConfig: { thinkingBudget: 0 },
        },
      }),
    });
  } catch {
    throw new TanyaError('Layanan AI tidak terjangkau', 502);
  }
  if (res.status === 429) throw new TanyaError('Kuota AI habis, coba lagi nanti', 503);
  if (!res.ok) throw new TanyaError(`Layanan AI membalas HTTP ${res.status}`, 502);
  let out;
  try {
    const body = await res.json();
    out = JSON.parse(body?.candidates?.[0]?.content?.parts?.map((p) => p.text ?? '').join('') ?? '');
  } catch {
    throw new TanyaError('Jawaban AI tidak terbaca', 502);
  }
  const known = new Set(input.points.map((p) => p.id));
  const sources = Array.isArray(out?.sources) ? [...new Set(out.sources.map(String).filter((s) => known.has(s)))] : [];
  const answer = typeof out?.answer === 'string' ? out.answer.trim().slice(0, 600) : '';
  // Tanpa sumber yang sah, di luar panduan, atau melanggar batas: aplikasi memakai jawaban luring.
  if (!answer || answer.includes('TIDAK_ADA') || sources.length === 0 || FORBIDDEN.test(answer)) {
    return { answer: null, sources: [], model };
  }
  return { answer, sources, model };
}
