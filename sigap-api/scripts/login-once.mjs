// Login ke MAGMA SEKALI, lalu simpan token ke .env (MAGMA_TOKEN).
// Login dibatasi 1x per jam per kredensial, jadi skrip ini menolak jalan
// jika login terakhir < 1 jam lalu atau token masih ada (pakai --force untuk paksa).
// Token dan secret tidak pernah dicetak ke layar.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const envPath = path.join(root, '.env');
const statePath = path.join(root, '.login-state.json');
const force = process.argv.includes('--force');

function readEnv() {
  if (!fs.existsSync(envPath)) throw new Error('.env belum ada. Salin dari .env.example dulu.');
  const lines = fs.readFileSync(envPath, 'utf8').split(/\r?\n/);
  const env = {};
  for (const l of lines) {
    const m = l.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
    if (m) env[m[1]] = m[2];
  }
  return { lines, env };
}

function writeEnv(lines, updates) {
  const done = new Set();
  const out = lines.map((l) => {
    const m = l.match(/^\s*([A-Z0-9_]+)\s*=/);
    if (m && m[1] in updates) {
      done.add(m[1]);
      return `${m[1]}=${updates[m[1]]}`;
    }
    return l;
  });
  for (const [k, v] of Object.entries(updates)) if (!done.has(k)) out.push(`${k}=${v}`);
  fs.writeFileSync(envPath, out.join('\n'), 'utf8');
}

const { lines, env } = readEnv();
const { MAGMA_BASE_URL: base, MAGMA_APP_ID: appId, MAGMA_SECRET_KEY: secret } = env;
if (!base || !appId || !secret) {
  console.error('MAGMA_BASE_URL, MAGMA_APP_ID, MAGMA_SECRET_KEY wajib diisi di .env');
  process.exit(1);
}
if (env.MAGMA_TOKEN && !force) {
  console.log('MAGMA_TOKEN sudah ada di .env. Tidak login ulang (pakai --force jika token ditolak).');
  process.exit(0);
}
if (fs.existsSync(statePath)) {
  const { lastLoginAt } = JSON.parse(fs.readFileSync(statePath, 'utf8'));
  const waitMs = lastLoginAt + 60 * 60 * 1000 - Date.now();
  if (waitMs > 0) {
    console.error(`Login terakhir < 1 jam lalu. Tunggu ${Math.ceil(waitMs / 60000)} menit lagi.`);
    process.exit(1);
  }
}

fs.writeFileSync(statePath, JSON.stringify({ lastLoginAt: Date.now() }), 'utf8');
const qs = new URLSearchParams({ app_id: appId, secret_key: secret });
const res = await fetch(`${base.replace(/\/+$/, '')}/api/login/stakeholder?${qs}`, {
  method: 'POST',
  headers: { Accept: 'application/json' },
  signal: AbortSignal.timeout(20000),
});
const text = await res.text();
let body = null;
try {
  body = JSON.parse(text);
} catch {}

if (!res.ok || !body?.token) {
  const ra = res.headers.get('retry-after');
  console.error(`Login gagal: HTTP ${res.status}${ra ? `, Retry-After ${ra}s` : ''}. Pesan: ${body?.message ?? '(bukan JSON)'}`);
  process.exit(1);
}

writeEnv(lines, { MAGMA_TOKEN: body.token, MAGMA_TOKEN_EXPIRES_AT: body.expired_at ?? '' });
console.log(`Login berhasil. Token disimpan di .env. expired_at=${body.expired_at}, days_remaining=${body.days_remaining}`);
