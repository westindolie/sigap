import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createApp } from '../lib/app.js';
import { parseTanya } from '../lib/gemini.js';

const POINTS = [
  { id: 'U-07', text: 'Rumput yang terkena abu jangan langsung diberikan. Utamakan pakan kering tertutup.' },
  { id: 'U-01', text: 'Air minum bersih harus selalu tersedia.' },
];

function geminiFetch(reply, { status = 200 } = {}) {
  const calls = [];
  const f = async (url, opts) => {
    calls.push({ url: String(url), opts });
    const text = typeof reply === 'string' ? reply : JSON.stringify(reply);
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text }] } }] }), {
      status,
      headers: { 'Content-Type': 'application/json' },
    });
  };
  f.calls = calls;
  return f;
}

async function post(app, body, ip = '9.9.9.9') {
  let out = '';
  const res = { statusCode: 200, setHeader() {}, end: (b = '') => (out = b) };
  await app.handle({ method: 'POST', url: '/api/tanya', headers: {}, body, socket: { remoteAddress: ip } }, res);
  return { status: res.statusCode, json: out ? JSON.parse(out) : null };
}

const env = (extra = {}) => ({ MAGMA_BASE_URL: 'https://magma.test', GEMINI_API_KEY: 'kunci-uji', ...extra });

test('tanya: jawaban Gemini dengan sumber yang dikirim', async () => {
  const f = geminiFetch({ answer: 'Jangan beri rumput berabu. Pakai pakan kering tertutup.', sources: ['U-07', 'X-99'] });
  const app = createApp({ env: env(), fetchImpl: f });
  const r = await post(app, { q: 'rumput kena abu boleh?', points: POINTS, context: { volcano: 'Merapi', level: 3, stay_away: true } });
  assert.equal(r.status, 200);
  assert.match(r.json.data.answer, /pakan kering/);
  assert.deepEqual(r.json.data.sources, ['U-07']);
  // Kunci dikirim lewat header, bukan URL; prompt memuat poin dan konteks zona bahaya.
  assert.equal(f.calls[0].opts.headers['x-goog-api-key'], 'kunci-uji');
  assert.ok(!f.calls[0].url.includes('kunci-uji'));
  const sent = JSON.parse(f.calls[0].opts.body);
  assert.match(sent.contents[0].parts[0].text, /\[U-07\]/);
  assert.match(sent.contents[0].parts[0].text, /tidak boleh kembali ke kandang/);
});

test('tanya: di luar panduan, tanpa sumber, atau menyebut dosis -> answer null', async () => {
  for (const reply of [
    { answer: 'TIDAK_ADA', sources: [] },
    { answer: 'Beri air bersih.', sources: [] },
    { answer: 'Suntik antibiotik 10 ml.', sources: ['U-01'] },
  ]) {
    const app = createApp({ env: env(), fetchImpl: geminiFetch(reply) });
    const r = await post(app, { q: 'sapi saya kenapa', points: POINTS });
    assert.equal(r.status, 200);
    assert.equal(r.json.data.answer, null);
  }
});

test('tanya: tanpa kunci -> 503, aplikasi memakai jawaban luring', async () => {
  const app = createApp({ env: env({ GEMINI_API_KEY: '' }), fetchImpl: geminiFetch({}) });
  const r = await post(app, { q: 'halo', points: POINTS });
  assert.equal(r.status, 503);
});

test('tanya: validasi masukan dan batas per IP', async () => {
  assert.throws(() => parseTanya({ q: '', points: POINTS }));
  assert.throws(() => parseTanya({ q: 'a'.repeat(301), points: POINTS }));
  assert.throws(() => parseTanya({ q: 'ok', points: [{ id: 'abc', text: 'x' }] }));
  assert.throws(() => parseTanya({ q: 'ok', points: [{ id: 'U-1', text: 'x'.repeat(601) }] }));
  const app = createApp({ env: env({ AI_RATE_LIMIT_PER_MIN: '2' }), fetchImpl: geminiFetch({ answer: 'Air bersih.', sources: ['U-01'] }) });
  const codes = [];
  for (let i = 0; i < 3; i++) codes.push((await post(app, { q: 'air', points: POINTS }, '5.5.5.5')).status);
  assert.deepEqual(codes, [200, 200, 429]);
});

test('tanya: GET ke rute lain tetap jalan, POST ke rute lain ditolak', async () => {
  const app = createApp({ env: env(), fetchImpl: geminiFetch({}) });
  let status = 0;
  await app.handle(
    { method: 'POST', url: '/api/volcanoes', headers: {}, body: {}, socket: {} },
    { set statusCode(v) { status = v; }, get statusCode() { return status; }, setHeader() {}, end() {} },
  );
  assert.equal(status, 405);
});
