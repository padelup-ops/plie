import { clientIp, countryFor } from '../geo.js';
import { Bucket, createFilter } from './filter.js';
import { createPostOffice } from './post.js';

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
 * The letters: a small JSON API under /v1, next to the chat.
 *
 * Every request names its mailbox with the `x-device` header: the random id the app drew at
 * install (the same one the chat uses), known to that app alone. `x-lang` gives the language of the app.
 *
 * `chatBan(deviceId)` says until when the chat has suspended this device, or 0: someone
 * suspended there cannot write letters either.
 *
 * `seen(deviceId, ip)` is told of every request an app makes: an open app checks its mailbox every
 * few seconds, wherever the person is in it, which is how the chat knows who is around.
 */
export function createLetters(config, { pusher, chatBan = () => 0, seen = () => {}, log = console, now } = {}) {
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

  async function api(req, res, url) {
    const ip = clientIp(req);
    if (!allowed(ip)) return json(res, 429, { error: 'rate' });
    const deviceId = req.headers['x-device'];
    if (typeof deviceId !== 'string' || deviceId.length < 8 || deviceId.length > 128) {
      return json(res, 400, { error: 'device' });
    }
    seen(deviceId, ip);
    const body = req.method === 'POST' ? await readJson(req) : {};
    if (body === null) return json(res, 400, { error: 'body' });

    const route = `${req.method} ${url.pathname.slice(3)}`;
    const device = post.visit(deviceId, { country: countryFor(req, ip), lang: String(req.headers['x-lang'] ?? 'en') });
    /** Answer with the outcome and, when it went through, the mailbox as it now stands. */
    const done = (result) =>
      result.error
        ? json(res, STATUS[result.error] ?? 400, result)
        : json(res, 200, { ...result, box: post.box(device) });
    /** Writing is closed to someone the chat has suspended. */
    const writing = (write) => {
      const until = chatBan(deviceId);
      return done(until ? { error: 'banned', until } : write());
    };

    if (route === 'GET /box') return json(res, 200, { ok: true, box: post.box(device) });
    if (route === 'POST /hello') {
      if ('push' in body) post.setPush(device, body.push);
      post.deliver();
      return json(res, 200, { ok: true, box: post.box(device) });
    }
    if (route === 'POST /letters') return writing(() => post.send(device, body.text, { share: body.share === true }));
    if (route === 'DELETE /me') return json(res, 200, post.erase(device));

    const match = /^\/letters\/([\w-]{6,24})(?:\/(open|reply|report|block))?$/.exec(url.pathname.slice(3));
    if (match) {
      const [, id, action] = match;
      if (req.method === 'DELETE' && !action) return done(post.remove(device, id));
      if (req.method === 'POST' && action === 'open') return done(post.open(device, id));
      if (req.method === 'POST' && action === 'reply') return writing(() => post.reply(device, id, body.text));
      if (req.method === 'POST' && action === 'report') return done(post.report(device, id, body.reason));
      if (req.method === 'POST' && action === 'block') return done(post.block(device, id));
    }
    return json(res, 404, { error: 'route' });
  }

  /** Answers a request made to /v1/…; the caller has already allowed other origins. */
  function handle(req, res, url) {
    if (req.method === 'OPTIONS') {
      res.setHeader('access-control-allow-methods', 'GET, POST, DELETE, OPTIONS');
      res.setHeader('access-control-allow-headers', 'content-type, x-device, x-lang');
      res.setHeader('access-control-max-age', '86400');
      res.statusCode = 204;
      return res.end();
    }
    return api(req, res, url).catch((err) => {
      log.error('[letters]', err);
      if (!res.headersSent) json(res, 500, { error: 'server' });
    });
  }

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
    post.close();
  }

  return { handle, post, close };
}
