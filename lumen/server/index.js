// Serveur unique : fichiers statiques + WebSocket des parties.
// Aucune base de données, aucun compte : tout est en mémoire.
import http from 'node:http';
import { readFile, stat } from 'node:fs/promises';
import { createReadStream } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { Hub } from './rooms.js';
import { makePassCheck } from './pass.js';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const PUBLIC = path.join(ROOT, 'public');
const SHARED = path.join(ROOT, 'shared');
const SITE = path.join(ROOT, 'site'); // site vitrine, servi sous /site/
const PORT = Number(process.env.PORT) || 8080;

const MIME = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.webmanifest': 'application/manifest+json',
  '.svg': 'image/svg+xml', '.png': 'image/png', '.wasm': 'application/wasm', '.task': 'application/octet-stream',
  '.ico': 'image/x-icon', '.jpg': 'image/jpeg', '.txt': 'text/plain; charset=utf-8', '.woff2': 'font/woff2',
};

function resolveFile(urlPath) {
  let p = decodeURIComponent(urlPath.split('?')[0]);
  if (p === '/') p = '/index.html';
  if (p === '/site/') p = '/site/index.html';
  const base = p.startsWith('/shared/') ? SHARED : p.startsWith('/site/') ? SITE : PUBLIC;
  const rel = p.startsWith('/shared/') ? p.slice('/shared/'.length) : p.startsWith('/site/') ? p.slice('/site/'.length) : p.slice(1);
  const full = path.normalize(path.join(base, rel));
  if (full !== base && !full.startsWith(base + path.sep)) return null; // pas de sortie du dossier
  return full;
}

const server = http.createServer(async (req, res) => {
  if (req.url === '/healthz') { res.writeHead(200, { 'content-type': 'text/plain' }); return res.end('ok'); }
  if (req.method !== 'GET' && req.method !== 'HEAD') { res.writeHead(405); return res.end(); }
  if (req.url.split('?')[0] === '/site') { res.writeHead(301, { location: '/site/' }); return res.end(); }
  const file = resolveFile(req.url);
  try {
    if (!file) throw new Error('bad path');
    const st = await stat(file);
    if (!st.isFile()) throw new Error('not a file');
    const ext = path.extname(file);
    const heavy = file.includes(`${path.sep}vendor${path.sep}`);
    res.writeHead(200, {
      'content-type': MIME[ext] ?? 'application/octet-stream',
      'content-length': st.size,
      'cache-control': heavy ? 'public, max-age=604800, immutable' : 'no-cache',
      'permissions-policy': 'camera=(self), accelerometer=(self), gyroscope=(self), magnetometer=(self)',
      'x-content-type-options': 'nosniff',
    });
    if (req.method === 'HEAD') return res.end();
    createReadStream(file).pipe(res);
  } catch {
    // application monopage : un lien d'invitation /?join=CODE retombe sur index.html
    if (!path.extname(req.url.split('?')[0])) {
      const html = await readFile(path.join(PUBLIC, 'index.html'));
      res.writeHead(200, { 'content-type': MIME['.html'], 'cache-control': 'no-cache' });
      return res.end(html);
    }
    res.writeHead(404, { 'content-type': 'text/plain' }); res.end('404');
  }
});

// PASS_DEV_TOKEN : jeton de développement pour les tests de bout en bout. Ne jamais le définir en production.
const hub = new Hub({ passCheck: makePassCheck({ devToken: process.env.PASS_DEV_TOKEN || null }) });
const wss = new WebSocketServer({ server, path: '/ws', maxPayload: 16 * 1024 });

wss.on('connection', (ws) => {
  const conn = hub.connect((msg) => { if (ws.readyState === ws.OPEN) ws.send(JSON.stringify(msg)); });
  ws.isAlive = true;
  let budget = 60; // anti-inondation : 60 messages d'avance, +30/s
  let last = Date.now();
  ws.on('pong', () => { ws.isAlive = true; });
  ws.on('message', (data) => {
    const now = Date.now();
    budget = Math.min(60, budget + ((now - last) / 1000) * 30); last = now;
    if (budget < 1) return;
    budget -= 1;
    let msg; try { msg = JSON.parse(data.toString()); } catch { return; }
    hub.handle(conn, msg);
  });
  ws.on('close', () => hub.disconnect(conn));
  ws.on('error', () => {});
});

setInterval(() => hub.tick(), 200);
setInterval(() => {
  for (const ws of wss.clients) {
    if (!ws.isAlive) { ws.terminate(); continue; }
    ws.isAlive = false; ws.ping();
  }
}, 15_000);

server.listen(PORT, () => console.log(`Lumen Clash : http://localhost:${PORT}`));
