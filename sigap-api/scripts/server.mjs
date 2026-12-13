// Server lokal (dev / self-host). Pengganti open source untuk hosting Vercel:
// jalan di Node mana pun, tanpa dependensi.
//   npm run dev   -> http://localhost:8797/api/health
import http from 'node:http';
import { createApp } from '../lib/app.js';

const app = createApp();
const port = Number(process.env.PORT) || 8797;

http
  .createServer((req, res) => app.handle(req, res))
  .listen(port, () => console.log(`SIGAP API jalan di http://localhost:${port}`));
