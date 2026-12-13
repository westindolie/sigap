// Fungsi serverless Vercel. Semua /api/* diarahkan ke sini lewat vercel.json.
// Instance app dibuat sekali per container supaya cache & token terpakai ulang.
import { createApp } from '../lib/app.js';

const app = createApp();

export default function handler(req, res) {
  const url = new URL(req.url, 'http://localhost');
  const p = url.searchParams.get('__path');
  return app.handle(req, res, p !== null ? `/api/${p}` : undefined);
}
