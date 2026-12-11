import http from 'node:http';
import { clientIp, countryFor } from './geo.js';
import { Bucket, createFilter } from './filter.js';
import { isModerator, legalPage, moderationPage, pageLanguage, supportPage } from './legal.js';
import { createPostOffice } from './post.js';
import { createPusher } from './push.js';

const MAX_BODY = 8 * 1024;
/** HTTP status for each way a request can be turned down. */
const STATUS = { banned: 403, gone: 404, rate: 429, waiting: 429 };

function readJson(req) {
  return new Promise((resolve) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY) {
        resolve(null);
        req.destroy();
      } else chunks.push(chunk);
    });
    req.on('end', () => {
      if (!chunks.length) return resolve({});
      try {
        const body = JSON.parse(Buffer.concat(chunks).toString('utf8'));
        resolve(body && typeof body === 'object' ? body : null);
      } catch {
        resolve(null);
      }
    });
    req.on('error', () => resolve(null));
  });
}

/**
 * The Dearwho server: a small JSON API for the app, and the public pages.
 *
 * Every /v1 request names its mailbox with the `x-device` header: the random id the app drew
 * at install, known to that app alone. `x-lang` gives the language of the app.
 */
export function createApp(config, { log = console, now } = {}) {
  const pusher = createPusher(config.apns, log);
  const post = createPostOffice({ config, filter: createFilter({ allowLinks: config.allowLinks }), pusher, log, now });
  /** @type {Map<string, Bucket>} one per IP address, forgotten when idle */
  const buckets = new Map();

  function allowed(ip) {
    let bucket = buckets.get(ip);
    if (!bucket) buckets.set(ip, (bucket = new Bucket(config.requestsPerMinute, config.requestsPerMinute / 60)));
    return bucket.take();
  }

  function json(res, status, body) {
    res.statusCode = status;
    res.setHeader('content-type', 'application/json; charset=utf-8');
    res.setHeader('cache-control', 'no-store');
    res.end(JSON.stringify(body));
  }

  function html(res, body) {
    res.setHeader('content-type', 'text/html; charset=utf-8');
    res.end(body);
  }

  async function api(req, res, url) {
    const ip = clientIp(req);
    if (!allowed(ip)) return json(res, 429, { error: 'rate' });
    const deviceId = req.headers['x-device'];
    if (typeof deviceId !== 'string' || deviceId.length < 8 || deviceId.length > 128) {
      return json(res, 400, { error: 'device' });
    }
    const body = req.method === 'POST' ? await readJson(req) : {};
    if (body === null) return json(res, 400, { error: 'body' });

    const route = `${req.method} ${url.pathname.slice(3)}`;
    const device = post.visit(deviceId, { country: countryFor(req, ip), lang: String(req.headers['x-lang'] ?? 'en') });
    /** Answer with the outcome and, when it went through, the mailbox as it now stands. */
    const done = (result) =>
      result.error
        ? json(res, STATUS[result.error] ?? 400, result)
        : json(res, 200, { ...result, box: post.box(device) });

    if (route === 'GET /box') return json(res, 200, { ok: true, box: post.box(device) });
    if (route === 'POST /hello') {
      if ('push' in body) post.setPush(device, body.push);
      post.deliver();
      return json(res, 200, { ok: true, box: post.box(device) });
    }
    if (route === 'POST /letters') return done(post.send(device, body.text));
    if (route === 'DELETE /me') return json(res, 200, post.erase(device));

    const match = /^\/letters\/([\w-]{6,24})(?:\/(open|reply|report))?$/.exec(url.pathname.slice(3));
    if (match) {
      const [, id, action] = match;
      if (req.method === 'DELETE' && !action) return done(post.remove(device, id));
      if (req.method === 'POST' && action === 'open') return done(post.open(device, id));
      if (req.method === 'POST' && action === 'reply') return done(post.reply(device, id, body.text));
      if (req.method === 'POST' && action === 'report') return done(post.report(device, id, body.reason));
    }
    return json(res, 404, { error: 'route' });
  }

  const server = http.createServer((req, res) => {
    const url = new URL(req.url ?? '/', 'http://localhost');
    res.setHeader('access-control-allow-origin', '*');
    if (req.method === 'OPTIONS') {
      res.setHeader('access-control-allow-methods', 'GET, POST, DELETE, OPTIONS');
      res.setHeader('access-control-allow-headers', 'content-type, x-device, x-lang');
      res.setHeader('access-control-max-age', '86400');
      res.statusCode = 204;
      return res.end();
    }
    if (url.pathname.startsWith('/v1/')) {
      return api(req, res, url).catch((err) => {
        log.error('[api]', err);
        if (!res.headersSent) json(res, 500, { error: 'server' });
      });
    }
    if (url.pathname === '/health') return json(res, 200, { ok: true, push: pusher.enabled });
    if (url.pathname === '/stats') return json(res, 200, { ok: true, ...post.stats() });
    if (url.pathname === '/legal' || url.pathname === '/support') {
      const lang = pageLanguage(url, req.headers['accept-language']);
      return html(
        res,
        url.pathname === '/legal'
          ? legalPage(config.contactEmail, lang, { letters: config.letterRetentionDays, reports: config.reportRetentionDays })
          : supportPage(config.contactEmail, lang),
      );
    }
    if (url.pathname === '/moderation' && isModerator(url.searchParams.get('key'), config.adminKey)) {
      res.setHeader('cache-control', 'no-store');
      res.setHeader('x-robots-tag', 'noindex');
      return html(
        res,
        moderationPage(post.reports(), {
          retentionDays: config.reportRetentionDays,
          banThreshold: config.reportBanThreshold,
          windowDays: Math.round(config.reportWindowMs / 86_400_000),
          banDays: Math.round(config.banMs / 86_400_000),
        }),
      );
    }
    res.statusCode = url.pathname === '/' ? 200 : 404;
    res.setHeader('content-type', 'text/plain; charset=utf-8');
    res.end(url.pathname === '/' ? 'Dearwho — le bureau de poste.\n' : 'Not found\n');
  });

  const timers = [
    // Letters that could not be handed out when they came in (a block, a ban that has since lifted) get another go.
    setInterval(() => post.deliver(), 60_000),
    setInterval(() => post.purge(), 6 * 3600_000),
    setInterval(() => buckets.clear(), 10 * 60_000),
  ];
  for (const timer of timers) timer.unref();
  post.purge();

  function close() {
    for (const timer of timers) clearInterval(timer);
    pusher.close();
    return new Promise((resolve) =>
      server.close(() => {
        post.close();
        resolve();
      }),
    );
  }

  return { server, post, pusher, close };
}
